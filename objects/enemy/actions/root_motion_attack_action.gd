extends EnemyAction
class_name RootMotionAttackAction

## Close in, then play one attack clip whose travel comes from its root bone —
## a lunge, a stab, a charge, a hop back. How far and how fast the creature moves
## is authored in Blender on `Root`, not tuned here; `motion_scale` stretches it.
##
## Needs the AnimationPlayer's `root_motion_track` set (see EnemyAction's Root
## motion section). Without it the clip plays in place.
##
## Aim: the creature turns toward the player until `track_until` of the clip, then
## locks that facing for the rest — so the lunge commits to where the player was
## and can be sidestepped. Progress is read off the animation's clock, so
## `speed_scale` retimes the tracking and the hit window with the clip.

@export_group("Clip")
## The root-motion clip to play.
@export var animation: StringName = &"mani/StabWithRootMotion"
## Playback rate. Also speeds the travel: the same distance in less time.
@export var speed_scale: float = 1.0
## Multiplies the authored travel (1 = as animated). For quick tuning before the
## clip is re-authored; large values make the feet slide.
@export var motion_scale: float = 1.0
## Crossfade into the clip. 0 = snap, which keeps the first frame's root motion
## exact.
@export var blend_time: float = 0.1

@export_group("Aim")
## Normalized clip time until which the creature keeps turning toward the player.
## 0 = lock at the start.
@export_range(0.0, 1.0, 0.05) var track_until: float = 0.25
## How fast it turns while tracking, in degrees per second.
@export var turn_speed_deg: float = 540.0

@export_group("Damage")
## Normalized window during which the hitbox is live.
@export_range(0.0, 1.0, 0.01) var hit_window_start: float = 0.35
@export_range(0.0, 1.0, 0.01) var hit_window_end: float = 0.65
@export var damage: int = 1
@export var knockback_force: float = 10.0
@export var knockback_up: float = 2.0
@export var knockback_duration: float = 0.2

@export_group("Sound")
## Played as the clip starts. Empty = silent.
@export var windup_sound: AudioStream = preload("res://assets/sounds/weapon-raise.wav")
@export var windup_sound_volume_db: float = 0.0
## Played when the hit window opens, hit or miss. Empty = silent.
@export var strike_sound: AudioStream = preload("res://assets/sounds/metal-impact.wav")
@export var strike_sound_volume_db: float = 0.0
## Random pitch spread (0.1 = ±10%) for both sounds.
@export_range(0.0, 0.5, 0.01) var pitch_variation: float = 0.1

@export_group("Approach")
## Distance it closes to before attacking. Leave room for the clip's own travel:
## a 2 m lunge started at 2.5 m ends just short of the player. 0 = no approach.
@export var attack_range: float = 2.5
@export var approach_speed: float = 4.0
## Give up approaching after this long.
@export var approach_timeout: float = 4.0

@export_group("Recovery")
## Seconds it stands still after the clip, before the brain picks again.
@export var recovery: float = 0.3


func run(token: int) -> bool:
	if anim == null or not anim.has_animation(animation):
		push_warning("[RootMotionAttack] %s: no clip '%s'." % [String(name), String(animation)])
		await get_tree().physics_frame
		return false
	if attack_range > 0.0 and not await approach_player(token, attack_range, approach_speed, approach_timeout):
		return false

	anim.speed_scale = speed_scale
	anim.play(animation, blend_time)
	Sfx.play_on(body, windup_sound, windup_sound_volume_db, pitch_variation)

	var yaw: float = body.rotation.y
	var open: bool = false
	while anim.current_animation == String(animation):
		if not still_running(token):
			return false
		var t: float = 0.0
		if anim.current_animation_length > 0.0:
			t = anim.current_animation_position / anim.current_animation_length

		var target: Node3D = get_player()
		if t <= track_until and is_instance_valid(target):
			var max_turn: float = deg_to_rad(turn_speed_deg) * get_physics_process_delta_time()
			var want: float = yaw_toward(target.global_position)
			yaw += clampf(angle_difference(yaw, want), -max_turn, max_turn)
		drive_root_motion(yaw, motion_scale)

		var should_open: bool = t >= hit_window_start and t <= hit_window_end
		if should_open != open:
			open = should_open
			if open:
				open_hitbox(damage, knockback_force, knockback_up, knockback_duration, 1.0)
				Sfx.play_on(body, strike_sound, strike_sound_volume_db, pitch_variation)
			else:
				close_hitbox()

		await get_tree().physics_frame

	close_hitbox()
	anim.speed_scale = 1.0
	if not still_running(token):
		return false
	return await wait_still(recovery, token)


func on_abort() -> void:
	super.on_abort()
	if anim and anim.current_animation == String(animation):
		anim.stop()
