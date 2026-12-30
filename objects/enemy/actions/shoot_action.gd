extends EnemyAction
class_name ShootAction

## Fire a volley of straight bolts: one shooting clip per shot, with the bolt
## leaving on its release frame.
##
## The SHOT COUNT is rolled once, when the action starts. A volley ends early if
## the action's line-of-sight condition stops holding between shots.
##
## Aim: before EVERY shot the creature follows the player until `aim_lock_frame`,
## then commits to where they were. The bolt neither leads nor homes, so moving
## sideways once the aim locks dodges it. Timing is read off the animation's clock.
##
## FOLLOW-UPS ARE CHILD NODES, as in AttackComboAction: each child EnemyAction is
## awaited once after the whole volley, gated by its own `chance`. A HoldPostAction
## here is the pause between volleys. Keep `timeout` above the longest volley plus
## its follow-ups, or the brain cuts it short.

@export_group("Volley")
## Shots per use of this action, rolled between these two.
@export_range(1, 10, 1) var min_shots: int = 1
@export_range(1, 10, 1) var max_shots: int = 3

@export_group("Bolt")
## Flight speed in metres per second. The player runs at 6.
@export var bolt_speed: float = 14.0
## Scene to fire. Needs a CrossbowBolt-style launch().
@export var bolt_scene: PackedScene = preload("res://objects/enemy/weapons/CrossbowBolt.tscn")
## Node the bolt leaves from. Only its position is used. Empty = the body.
@export var emitter_path: NodePath

@export_group("Clip")
@export var animation: StringName = &"mani/ShootCrossbow"
## Blender frame the bolt leaves on.
@export var release_frame: int = 17
## Blender frame the aim stops following the player. Earlier = easier to dodge.
@export var aim_lock_frame: int = 12
## Frame rate the clip was authored at.
@export var clip_fps: float = 24.0
## Crossfade into the clip, in seconds.
@export var blend_time: float = 0.1

@export_group("Repeat Clip")
## Clip for the second shot onward, e.g. a shorter reload-and-fire. Empty = replay
## `animation` with its own frames, ignoring the two below.
@export var repeat_animation: StringName = &""
## Blender frame the bolt leaves on, in the repeat clip.
@export var repeat_release_frame: int = 17
## Blender frame the aim locks, in the repeat clip.
@export var repeat_aim_lock_frame: int = 12

@export_group("Aim")
## How fast it turns to follow the player, in degrees per second.
@export var turn_speed_deg: float = 540.0
## Height on the player it aims at, above their feet.
@export var aim_height: float = 1.0

@export_group("Damage")
@export var damage: int = 1
@export var knockback_force: float = 5.0
@export var knockback_up: float = 1.0
@export var knockback_duration: float = 0.15

@export_group("Sound")
@export var fire_sound: AudioStream = preload("res://assets/sounds/whoosh.wav")
@export var fire_sound_volume_db: float = 0.0
## Random pitch spread (0.1 = ±10%).
@export_range(0.0, 0.5, 0.01) var fire_pitch_variation: float = 0.1

var _emitter: Node3D = null


func _setup() -> void:
	if emitter_path != NodePath():
		_emitter = get_node_or_null(emitter_path) as Node3D
		if _emitter == null:
			push_warning("[ShootAction] %s: no emitter at '%s'." % [String(name), emitter_path])


func run(token: int) -> bool:
	# Rolled once, here, so the volley doesn't react to what the player does.
	var shots: int = randi_range(min_shots, maxi(min_shots, max_shots))
	for i: int in shots:
		if i > 0 and not _sight_satisfied():
			break
		var fired: bool = false
		if i > 0 and repeat_animation != &"":
			fired = await _shoot_once(token, repeat_animation, repeat_release_frame, repeat_aim_lock_frame)
		else:
			fired = await _shoot_once(token, animation, release_frame, aim_lock_frame)
		if not fired:
			return false

	for child: Node in get_children():
		var follow_up := child as EnemyAction
		if follow_up == null or not follow_up.enabled or randf() > follow_up.chance:
			continue
		if not await follow_up.run(token):
			return false
	return still_running(token)


## One shot: follow the player until the aim locks, fire on the release frame, let
## the clip finish.
func _shoot_once(token: int, clip: StringName, fire_frame: int, lock_frame: int) -> bool:
	var target: Node3D = get_player()
	if target == null or anim == null or not anim.has_animation(clip):
		push_warning("[ShootAction] %s: no player or no clip '%s'." % [String(name), String(clip)])
		await get_tree().physics_frame
		return false

	var lock_time: float = lock_frame / clip_fps
	var release_time: float = fire_frame / clip_fps
	var aim: Vector3 = target.global_position
	var yaw: float = body.rotation.y
	var fired: bool = false

	anim.speed_scale = 1.0
	anim.play(clip, blend_time)
	while anim.current_animation == String(clip):
		if not still_running(token):
			return false
		var now: float = anim.current_animation_position
		target = get_player()
		if now <= lock_time and target:
			aim = target.global_position
		var max_turn: float = deg_to_rad(turn_speed_deg) * get_physics_process_delta_time()
		yaw += clampf(angle_difference(yaw, yaw_toward(aim)), -max_turn, max_turn)
		drive(Vector3.ZERO)
		set_facing(yaw)
		if not fired and now >= release_time:
			fired = true
			_fire(aim + Vector3.UP * aim_height)
		await get_tree().physics_frame
	return still_running(token)


func _fire(aim: Vector3) -> void:
	var world: Node = get_tree().current_scene
	if world == null or bolt_scene == null:
		return
	var origin: Vector3 = _emitter.global_position if _emitter else body.global_position
	var bolt: Node = bolt_scene.instantiate()
	world.add_child(bolt)
	bolt.call("launch", origin, aim - origin, bolt_speed, damage,
			knockback_force, knockback_up, knockback_duration)
	Sfx.play_on(body, fire_sound, fire_sound_volume_db, fire_pitch_variation)


func on_abort() -> void:
	super.on_abort()
	if anim == null or anim.current_animation == "":
		return
	if anim.current_animation in [String(animation), String(repeat_animation)]:
		anim.stop()
