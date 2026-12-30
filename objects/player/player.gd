extends CharacterBody3D

## Emitted when damage lands (with the amount) — a HitReactComponent child connects
## to this to flash/shake, matching how Destructible drives enemy hit reactions.
signal hit(amount: int)

## Standard third-person character controller with a SpringArm3D camera rig, plus
## a Dark Souls-style lock-on mode driven by a sibling LockOnComponent.
##
## Free (unlocked) movement — works with mouse/keyboard and gamepad:
##   - Look: mouse motion or the right stick (look_*). Orbits the CameraPivot —
##     yaw around Y, clamped pitch — the SpringArm3D pulls the camera in on walls.
##   - Move: WASD/IJKL or the left stick (move_*), relative to the camera facing.
##     The visible Model turns to face the direction of travel.
##
## Locked movement (LockOnComponent reports a target):
##   - Camera auto-frames the target (free look is suppressed) and the FOV punches
##     in. Forward/back approaches/retreats along the player→target line and
##     left/right strafes tangentially, so you orbit the target; the Model faces
##     the target the whole time.
##
## The body itself never rotates — look lives on the pivot, facing on the Model.
## The capsule renders slightly left of center: the spring arm sits off to the
## right of the pivot (a shoulder offset), placed by a sphere cast so a wall on the
## right shortens it instead of being clipped through.
##
## Registers into the "player" group (GameManager finds the navigator and the HUD
## reads `hp` through it). Death/fall/Restart route through GameManager.

@export_category("Movement")
## Target horizontal speed (world units/sec).
@export var move_speed: float = 6.0
## How quickly velocity reaches the target on the ground (units/sec²-ish).
@export var ground_acceleration: float = 60.0
## Same, but while airborne (lower = floatier air control).
@export var air_acceleration: float = 12.0
## Upward velocity applied on jump.
@export var jump_velocity: float = 5.0
## Downward acceleration. 0 = use the project's default gravity.
@export var gravity_override: float = 0.0
## How quickly the model swings to face its target direction (radians/sec).
@export var turn_speed: float = 12.0
## How fast an external knockback impulse bleeds off (units/sec²). Lower = you
## slide further after a bump.
@export var knockback_damping: float = 18.0

@export_category("Look")
## Mouse look sensitivity, radians per pixel of motion.
@export var mouse_sensitivity: float = 0.0025
## Gamepad look speed, radians/sec at full stick deflection.
@export var gamepad_look_speed: float = 3.0
## Camera pitch clamp, in degrees.
@export var pitch_min_deg: float = -60.0
@export var pitch_max_deg: float = 70.0

@export_category("Lock-On")
## LockOnComponent that owns targeting. Referenced duck-typed (no class_name).
@export var lock_on_path: NodePath = ^"LockOnComponent"
## Shoulder offset (world units, to the camera's right) so the capsule sits left of
## center in free look. Higher = further left. Tunable live in the Inspector.
@export var camera_h_offset: float = 0.35
## Shoulder offset while locked — a touch more, to keep the target readable right.
@export var locked_h_offset: float = 0.5
## Camera FOV while locked (tighter than the base FOV for a punch-in).
@export var locked_fov: float = 50.0
## How fast the camera swings to frame the target (higher = snappier).
@export var frame_lerp_speed: float = 8.0
## How fast FOV / shoulder offset ease between free and locked.
@export var blend_speed: float = 6.0
## Radius of the sphere swept sideways from the pivot to place the shoulder: the
## gap kept between the camera and a wall on its right.
@export var shoulder_probe_radius: float = 0.3

@export_category("Camera Pull")
## How fast the spring arm eases out to a requested pull and back in (higher =
## snappier). Pulls come from outside — a bounce pad's path flight asks for one
## with set_camera_pull() — so the length is the pad's knob, this is the feel.
@export var camera_pull_speed: float = 3.0

@export_category("Weapon")
## Weapon instanced under the WeaponSocket on ready and fired with `attack`
## (semi/auto follows the weapon's own data). Swap it here to change loadout.
@export var weapon_scene: PackedScene = preload("res://objects/weapons/player/PlayerRifle.tscn")
## Socket the weapon is parented to. Under Model so it swings with the body's
## facing (which, when locked, points at the target).
@export var weapon_socket_path: NodePath = ^"Model/WeaponSocket"
## Unlocked aim converges shots on the camera's center ray at this distance (m).
@export var aim_distance: float = 50.0

@export_category("Health")
## Deliberately tiny. Health is now a countable row of pips rather than a bar, so
## every point lost is legible at a glance and one hit is a real event.
@export var max_hp: int = 6
## Seconds the player lies fallen before the level restarts, fade included.
## The restart button skips the wait.
@export_range(0.0, 10.0, 0.1, "suffix:s") var death_hold: float = 3.0
## Fade to black at the end of that hold.
@export_range(0.0, 5.0, 0.1, "suffix:s") var death_fade: float = 0.6

@export_category("Power")
## Currency dropped by creatures and spent on the expensive things — the Power
## Dive, and healing.
##
## The counterpart to energy, and the two are deliberately opposite in character:
## energy REGENERATES on its own, so it gates how often you can act; power is only
## earned by fighting, so it gates what you can afford to do with what you took
## off the enemies in front of you. Starting at zero means an encounter opens with
## nothing banked.
@export var max_power: int = 10
## Power the player spawns with (clamped to `max_power`). 0 is the design default —
## raise it to test power-costed abilities without farming drops first. Applied on
## every load, so a restart refills it to this.
@export_range(0, 100, 1) var starting_power: int = 0

@export_category("Energy")
## Size of the energy pool. Abilities spend from it; it refills over time so
## traversal moves (like the Power Dive) are always eventually available.
@export var max_energy: float = 100.0
## Energy regained per second.
@export var energy_regen: float = 20.0
## Energy spent per jump. The jump is suppressed if you can't afford it.
@export var jump_energy_cost: float = 8.0

@export_category("Sound")
## Played when the player lands from the air (a jump, a fall, a bounce). Clear it
## for silent landings.
@export var land_sound: AudioStream = preload("res://assets/sounds/robot_land.wav")
@export_range(-40.0, 12.0, 0.5, "suffix:dB") var land_sound_volume_db: float = 0.0
## Downward speed (m/s) a landing needs to make a sound, so stepping off a kerb
## or down a stair stays quiet. A 5 m/s jump lands at about 5.
@export_range(0.0, 20.0, 0.1) var land_min_speed: float = 2.5
## Random pitch spread per landing (0.08 = ±8%).
@export_range(0.0, 0.5, 0.01) var land_pitch_variation: float = 0.08
## Played when the player takes damage. Clear it for silence.
@export var hurt_sound: AudioStream = preload("res://assets/sounds/dunk.wav")
@export_range(-40.0, 12.0, 0.5, "suffix:dB") var hurt_sound_volume_db: float = 0.0
## Random pitch spread per hit (0.08 = ±8%).
@export_range(0.0, 0.5, 0.01) var hurt_pitch_variation: float = 0.08

@export_category("References")
## Pivot orbited for yaw/pitch. Holds the SpringArm3D + Camera3D.
@export var camera_pivot_path: NodePath = ^"CameraPivot"
## Visible body that turns to face its target direction.
@export var model_path: NodePath = ^"Model"
## The Camera3D on the spring arm (for FOV). Its parent SpringArm3D is slid
## sideways for the shoulder offset.
@export var camera_path: NodePath = ^"CameraPivot/SpringArm3D/Camera3D"

var hp: int = 0

## Current power. Starts at `starting_power` (0 by default); otherwise only ever
## granted by picking up a PowerDrop.
var power: int = 0

## Current energy. Regenerates toward max_energy every frame; abilities and jumps
## spend from it.
var energy: float = 0.0

## Cleared while a cutscene runs (Events.cutscene_started/finished). Input is
## ignored and the body coasts to a stop; the camera is handed back on finish.
var _control_enabled: bool = true
# Things currently holding control away from the player (a cutscene, an
# interaction). Counted rather than a bool so one ending can't hand control back
# while the other is still running.
var _control_locks: int = 0

## Seconds remaining in which an external impulse (bump combat) owns horizontal
## movement instead of input. See apply_knockback().
var _knockback_timer: float = 0.0
## What the current knockback is: &"hurt" or &"attack". See get_bounce().
var _bounce: StringName = &"hurt"
## Physics frame we died on (-1 = alive); the killing blow may still shove us.
var _death_frame: int = -1

## True while an ability (PowerSlamComponent) is driving our transform directly.
## Distinct from _control_enabled: that still runs gravity and move_and_slide,
## which would fight a scripted trajectory. See begin/end_scripted_move().
var _scripted_move: bool = false
## Who currently owns our transform, and whether anyone does. Tracked separately
## so "claimed by an anonymous caller" is distinguishable from "unclaimed" — see
## begin_scripted_move().
var _scripted_owner: Object = null
var _scripted_claimed: bool = false

var _pivot: Node3D = null
var _model: Node3D = null
var _camera: Camera3D = null
var _lock_on: Node = null
var _gravity: float = 0.0
var _yaw: float = 0.0
var _pitch: float = 0.0
var _base_fov: float = 65.0
## Shoulder offset for the current mode (free/locked), before wall clamping.
var _shoulder_wanted: float = 0.0
var _spring_arm: SpringArm3D = null
## The spring arm's length as authored, and the extra length currently asked for.
var _base_spring_length: float = 0.0
var _camera_pull: float = 0.0
## Drop the pull on the next landing (see clear_camera_pull_on_landing()).
var _camera_pull_until_floor: bool = false
var _shoulder_probe: SphereShape3D = null
var _weapon: Node = null
var _weapon_socket: Node3D = null
var _muzzle: Node3D = null
var _land_player: AudioStreamPlayer = null
var _hurt_player: AudioStreamPlayer = null
## The spring length eased toward base + pull, before CameraFeel's dolly is added.
var _spring_eased: float = 0.0
var _camera_feel: Node = null


func _ready() -> void:
	add_to_group("player")
	_pivot = get_node_or_null(camera_pivot_path) as Node3D
	_model = get_node_or_null(model_path) as Node3D
	_camera = get_node_or_null(camera_path) as Camera3D
	_lock_on = get_node_or_null(lock_on_path)
	_gravity = gravity_override if gravity_override > 0.0 \
		else float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	hp = max_hp
	power = clampi(starting_power, 0, max_power)  # 0 by default: earned, not granted
	energy = max_energy
	if _pivot:
		_yaw = _pivot.rotation.y
		_pitch = _pivot.rotation.x
	if _camera:
		_base_fov = _camera.fov
		_camera.h_offset = 0.0
		_spring_arm = _camera.get_parent() as SpringArm3D
		if _spring_arm:
			_base_spring_length = _spring_arm.spring_length
		_shoulder_wanted = camera_h_offset
		_place_shoulder(_shoulder_wanted)
	_weapon_socket = get_node_or_null(weapon_socket_path) as Node3D
	_spawn_weapon()
	_land_player = AudioStreamPlayer.new()
	_land_player.name = "LandSound"
	add_child(_land_player)
	_hurt_player = AudioStreamPlayer.new()
	_hurt_player.name = "HurtSound"
	add_child(_hurt_player)
	_spring_eased = _base_spring_length
	_camera_feel = get_node_or_null(^"CameraFeel")
	Events.cutscene_started.connect(_lock_control)
	Events.cutscene_finished.connect(_unlock_control)
	Events.interaction_started.connect(_on_interaction_started)
	Events.interaction_finished.connect(_on_interaction_finished)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Ease the spring arm toward its authored length plus any requested pull. In
## _process, not _physics_process, so it keeps easing during a scripted move
## (which returns early from the physics step).
func _process(delta: float) -> void:
	if _spring_arm == null:
		return
	if _camera_pull_until_floor and not _scripted_move and is_on_floor():
		_camera_pull_until_floor = false
		_camera_pull = 0.0
	var target: float = _base_spring_length + _camera_pull
	_spring_eased = lerpf(_spring_eased, target, 1.0 - exp(-camera_pull_speed * delta))
	# CameraFeel's hit punch rides on top of the eased length, so the ease never
	# swallows it.
	var dolly: float = float(_camera_feel.call("get_dolly")) if _camera_feel else 0.0
	_spring_arm.spring_length = maxf(_spring_eased - dolly, 0.5)


## Pull the camera back by `extra` metres (0 = back to normal). Eased, not
## snapped. Cancels a pending clear_camera_pull_on_landing().
func set_camera_pull(extra: float) -> void:
	_camera_pull = maxf(extra, 0.0)
	_camera_pull_until_floor = false


## Keep the current pull until the player next lands, then ease back in — for a
## flight that hands control back in mid-air.
func clear_camera_pull_on_landing() -> void:
	_camera_pull_until_floor = true


func _unhandled_input(event: InputEvent) -> void:
	# Dead, you can still look around.
	if not _control_enabled and not is_dead():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_apply_look(-motion.relative.x * mouse_sensitivity, -motion.relative.y * mouse_sensitivity)
	elif event.is_action_pressed(&"ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE \
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	# Energy regenerates regardless of what else is happening (cutscene, scripted
	# move, normal play) so abilities are always eventually back online.
	energy = minf(energy + energy_regen * delta, max_energy)
	if is_dead():
		_process_gamepad_look(delta)
		_process_lock_camera(delta)
	# An ability owns our transform this frame — don't touch it at all.
	if _scripted_move:
		return
	if not _control_enabled:
		_process_frozen(delta)
		return
	_process_gamepad_look(delta)
	_process_lock_camera(delta)
	_process_movement(delta)
	_process_weapon()


## While a cutscene owns control, or we're dead: no input, but keep the body honest — apply
## gravity and bleed off any horizontal momentum so it settles in place.
func _process_frozen(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	_knockback_timer = maxf(_knockback_timer - delta, 0.0)
	# Dead, we slide off the killing blow instead of stopping short.
	var damp: float = (knockback_damping if is_dead() else ground_acceleration) * delta
	velocity.x = move_toward(velocity.x, 0.0, damp)
	velocity.z = move_toward(velocity.z, 0.0, damp)
	_move_and_detect_landing()


func _lock_control() -> void:
	_control_locks += 1
	_control_enabled = false


## Control returns to the player once nothing holds it: reclaim the camera the
## cutscene or interaction borrowed.
func _unlock_control() -> void:
	_control_locks = maxi(_control_locks - 1, 0)
	if _control_locks > 0:
		return
	_control_enabled = true
	if _camera:
		_camera.current = true


func _on_interaction_started(_interaction: Node) -> void:
	_lock_control()


func _on_interaction_finished(_interaction: Node) -> void:
	_unlock_control()


## False while a cutscene or interaction owns control. Components that read input
## themselves (abilities, lock-on) check this so they stay quiet too.
func is_control_enabled() -> bool:
	return _control_enabled


## Where the player's facing lives (the body never rotates) — ActorDriver turns
## this rather than the body when a cutscene walks the player.
func get_facing_node() -> Node3D:
	return _model


## The camera the player normally sees through — interactions blend back to it.
func get_camera() -> Camera3D:
	return _camera


## Orbit the camera pivot: yaw around Y, pitch tilts the arm (clamped). Suppressed
## while locked — the auto-frame owns the pivot then (the LockOnComponent consumes
## the same look input for target switching).
func _apply_look(yaw_delta: float, pitch_delta: float) -> void:
	if _is_locked():
		return
	_yaw = wrapf(_yaw + yaw_delta, -PI, PI)
	_pitch = clampf(_pitch + pitch_delta, deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))
	if _pivot:
		_pivot.rotation.y = _yaw
		_pivot.rotation.x = _pitch


func _process_gamepad_look(delta: float) -> void:
	var look := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	if look != Vector2.ZERO:
		_apply_look(-look.x * gamepad_look_speed * delta, -look.y * gamepad_look_speed * delta)


## Blend FOV / shoulder offset toward the current mode every frame, and — when locked —
## swing the pivot so its forward (-Z) points at the target, framing it.
func _process_lock_camera(delta: float) -> void:
	var locked := _is_locked()
	var target: Node3D = _lock_target() if locked else null

	if _camera:
		var blend := clampf(blend_speed * delta, 0.0, 1.0)
		_camera.fov = lerpf(_camera.fov, locked_fov if locked else _base_fov, blend)
		_shoulder_wanted = lerpf(_shoulder_wanted, locked_h_offset if locked else camera_h_offset, blend)
		_place_shoulder(_shoulder_wanted)

	if not locked or target == null or _pivot == null:
		return

	var to := target.global_position - _pivot.global_position
	var horiz := Vector2(to.x, to.z).length()
	if horiz < 0.01:
		return
	var desired_yaw := atan2(-to.x, -to.z)
	var desired_pitch := clampf(atan2(to.y, horiz), deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))
	var t := clampf(frame_lerp_speed * delta, 0.0, 1.0)
	_yaw = lerp_angle(_yaw, desired_yaw, t)
	_pitch = lerpf(_pitch, desired_pitch, t)
	_pivot.rotation.y = _yaw
	_pivot.rotation.x = _pitch


func _process_movement(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed(&"jump") and spend_energy(jump_energy_cost):
		velocity.y = jump_velocity

	# A knockback impulse owns horizontal velocity for a moment — skip input
	# steering and let it bleed off, so the bounce actually reads.
	if _knockback_timer > 0.0:
		_knockback_timer -= delta
		var damp := knockback_damping * delta
		velocity.x = move_toward(velocity.x, 0.0, damp)
		velocity.z = move_toward(velocity.z, 0.0, damp)
		_move_and_detect_landing()
		return

	var input := Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	var target: Node3D = _lock_target() if _is_locked() else null
	var direction := _orbit_direction(input, target) if target != null \
		else _camera_relative_direction(input)

	var target_vel := direction * move_speed
	var accel := ground_acceleration if is_on_floor() else air_acceleration
	velocity.x = move_toward(velocity.x, target_vel.x, accel * delta)
	velocity.z = move_toward(velocity.z, target_vel.z, accel * delta)

	if target != null:
		_face_point(target.global_position, delta)
	elif direction.length_squared() > 0.001:
		_face_point(global_position + direction, delta)

	_move_and_detect_landing()


## move_and_slide(), noticing the frame we go from airborne to grounded. The fall
## speed is read BEFORE the slide, which zeroes it on touchdown.
func _move_and_detect_landing() -> void:
	var was_airborne: bool = not is_on_floor()
	var fall_speed: float = -velocity.y
	move_and_slide()
	if was_airborne and is_on_floor() and fall_speed >= land_min_speed:
		_play_land_sound()


func _play_hurt_sound() -> void:
	if hurt_sound == null or _hurt_player == null:
		return
	_hurt_player.stream = hurt_sound
	_hurt_player.volume_db = hurt_sound_volume_db
	_hurt_player.pitch_scale = 1.0 + randf_range(-hurt_pitch_variation, hurt_pitch_variation)
	_hurt_player.play()


func _play_land_sound() -> void:
	if land_sound == null or _land_player == null:
		return
	_land_player.stream = land_sound
	_land_player.volume_db = land_sound_volume_db
	_land_player.pitch_scale = 1.0 + randf_range(-land_pitch_variation, land_pitch_variation)
	_land_player.play()


## Slide the spring arm sideways from the pivot by as much of `offset` as is free:
## a sphere swept along the pivot's right axis stops at the first wall. The arm
## then casts back from there, so walls on that side are handled physically —
## continuous as the camera slides along them, unlike a ray from the arm's tip.
func _place_shoulder(offset: float) -> void:
	if _spring_arm == null or _pivot == null:
		return
	var side := offset
	if not is_zero_approx(offset) and is_inside_tree():
		if _shoulder_probe == null:
			_shoulder_probe = SphereShape3D.new()
		_shoulder_probe.radius = shoulder_probe_radius
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = _shoulder_probe
		query.transform = Transform3D(Basis.IDENTITY, _pivot.global_position)
		query.motion = _pivot.global_transform.basis.x.normalized() * offset
		query.collision_mask = _spring_arm.collision_mask
		query.exclude = [get_rid()]
		var fractions := get_world_3d().direct_space_state.cast_motion(query)
		side = offset * fractions[0]
	_spring_arm.position.x = side


## Map stick/WASD input onto the camera's yaw so "forward" is where you look.
## Only the yaw matters here — movement stays on the ground plane.
func _camera_relative_direction(input: Vector2) -> Vector3:
	var forward := Vector3(-sin(_yaw), 0.0, -cos(_yaw))  # pivot -Z, flattened
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))     # pivot +X, flattened
	return (right * input.x + forward * -input.y).normalized()


## Target-relative orbit: forward/back (input.y) runs along the player→target
## line; left/right (input.x) strafes tangentially, circling the target.
func _orbit_direction(input: Vector2, target: Node3D) -> Vector3:
	var to := target.global_position - global_position
	to.y = 0.0
	if to.length_squared() < 0.0001:
		return Vector3.ZERO
	var radial := to.normalized()                     # toward the target
	var tangent := Vector3(-radial.z, 0.0, radial.x)  # 90° on the ground plane
	var dir := radial * -input.y + tangent * input.x
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector3.ZERO


## Smoothly swing the visible model to face a world point (movement dir or target).
func _face_point(point: Vector3, delta: float) -> void:
	if not _model:
		return
	var to := point - global_position
	to.y = 0.0
	if to.length_squared() < 0.0001:
		return
	var target_yaw := atan2(-to.x, -to.z)
	_model.rotation.y = lerp_angle(_model.rotation.y, target_yaw, turn_speed * delta)


func _is_locked() -> bool:
	if _lock_on == null:
		return false
	return bool(_lock_on.call("is_locked"))


func _lock_target() -> Node3D:
	if _lock_on == null:
		return null
	var raw: Variant = _lock_on.call("get_target")
	return raw as Node3D if is_instance_valid(raw) else null


## Instance the weapon under the socket and tell it who owns it (so its hitscan
## excludes the player). Referenced duck-typed to dodge the class-cache lag.
func _spawn_weapon() -> void:
	if weapon_scene == null or _weapon_socket == null:
		return
	_weapon = weapon_scene.instantiate()
	_weapon_socket.add_child(_weapon)
	_weapon.set("owner_character", self)
	_muzzle = _weapon.get_node_or_null("Muzzle") as Node3D


## Poll the attack action and let the weapon decide (semi vs auto) whether to fire.
## Firing is gated on lock-on — you shoot the thing you're locked to.
func _process_weapon() -> void:
	if _weapon == null or not _is_locked():
		return
	var pressed := Input.is_action_pressed(&"attack")
	var just := Input.is_action_just_pressed(&"attack")
	if not bool(_weapon.call("should_fire_for_input", pressed, just)):
		return
	var muzzle_pos := _muzzle.global_position if _muzzle else (_weapon as Node3D).global_position
	_weapon.call("try_fire", _aim_direction(muzzle_pos))


## Where the shot goes: straight at the lock-on target when locked, otherwise
## converging on the camera's center ray so it tracks the crosshair.
func _aim_direction(muzzle_pos: Vector3) -> Vector3:
	if _is_locked():
		var target: Node3D = _lock_target()
		if target != null:
			var to_target := target.global_position - muzzle_pos
			if to_target.length_squared() > 0.0001:
				return to_target.normalized()
	if _camera:
		var focus := _camera.global_position - _camera.global_transform.basis.z * aim_distance
		var to_focus := focus - muzzle_pos
		if to_focus.length_squared() > 0.0001:
			return to_focus.normalized()
	return -global_transform.basis.z


## Teleport to `xform` and face along its -Z — for spawns and portal arrivals.
## Momentum and knockback are dropped so you don't arrive still sliding from the
## run-up; the camera swings to the new facing, keeping its pitch.
func place_at(xform: Transform3D) -> void:
	global_position = xform.origin
	velocity = Vector3.ZERO
	_knockback_timer = 0.0
	var forward: Vector3 = -xform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		return
	_yaw = atan2(-forward.x, -forward.z)
	if _pivot:
		_pivot.rotation.y = _yaw
	if _model:
		_model.rotation.y = _yaw


## Shove the player with an external impulse (BumpCombatComponent uses this on a
## landed bump). Movement input is suppressed for `duration` so the hit reads;
## overlapping calls keep the longest remaining window rather than cutting it short.
## `bounce` says why, for the pose: &"hurt" (something hit us) or &"attack" (we
## came off something we struck). The latest call wins.
func apply_knockback(impulse: Vector3, duration: float, bounce: StringName = &"hurt") -> void:
	if is_dead() and _death_frame != Engine.get_physics_frames():
		return
	_bounce = bounce
	velocity.x = impulse.x
	velocity.z = impulse.z
	if impulse.y > 0.0:
		velocity.y = impulse.y
	_knockback_timer = maxf(_knockback_timer, duration)


## The knockback in progress: &"hurt", &"attack", or &"" for none.
func get_bounce() -> StringName:
	return _bounce if _knockback_timer > 0.0 and not _scripted_move else &""


## Fling the player along `impulse` while LEAVING THEM IN CONTROL — for bounce
## pads and other traversal boosts. The counterpart to apply_knockback(), and the
## difference is the point: a knockback suppresses input so the hit reads, which
## would be miserable on a launch you are supposed to steer out of.
##
## Existing motion along the launch axis is cancelled first, so the height you get
## is the height the pad promises. Without that, landing on a pad fast enough
## (falling at -20 into a +14 pad) would subtract into no launch at all — the
## harder you fell, the less it would do.
##
## A launch also clears any active knockback: hitting a pad should hand control
## back, not leave you coasting through a bounce you can't steer.
func launch(impulse: Vector3) -> void:
	# A scripted move (a Power Dive) owns our transform outright; a pad must not
	# fight the curve it is flying. Nor does a pad bounce a body lying on it.
	if _scripted_move or is_dead():
		return
	var axis := impulse.normalized()
	if axis.length_squared() > 0.0001:
		velocity -= axis * velocity.dot(axis)
	velocity += impulse
	_knockback_timer = 0.0


## Add to our velocity from an outside force while LEAVING INPUT ALONE — for a
## sustained pull or push the player is meant to fight, like being sucked toward a
## mouth.
##
## The third member of the family, and the distinctions matter: apply_knockback()
## overrides velocity and suppresses input (you have been hit, you are going);
## launch() replaces motion along one axis but keeps you steering (you have been
## fired somewhere); this one only ADDS, so the player's own acceleration is still
## fighting it every frame.
##
## That fight is the mechanic. Each frame the puller adds `pull` and the player's
## movement code pulls velocity back toward their input by `ground_acceleration`,
## so the net drag is the difference between them. A pull weaker than the player's
## acceleration is escapable by running; a much stronger one is inevitable. Tune it
## between those and getting swallowed becomes a thing you can lose rather than a
## thing that happens to you.
func apply_external_velocity(delta_v: Vector3) -> void:
	# A scripted move owns our transform outright; nothing may push it around.
	if _scripted_move:
		return
	velocity += delta_v


## Restore energy. Called duck-typed. Clamped to max.
func restore_energy(amount: float) -> void:
	energy = minf(energy + amount, max_energy)


## Spend energy on a jump or ability. All-or-nothing: returns false and spends
## nothing if we can't afford it, so callers can gate on the return value.
func spend_energy(amount: float) -> bool:
	if not can_afford_energy(amount):
		return false
	energy -= amount
	return true


## Could we afford this, without spending it?
##
## Separate from spend_energy() so an ability that costs SEVERAL resources can ask
## about all of them before committing to any — otherwise a Power Dive short on
## power would still have taken the energy, and the input would read as the game
## eating a button press and a chunk of your bar.
func can_afford_energy(amount: float) -> bool:
	return amount <= 0.0 or energy >= amount


## Grant power (a PowerDrop, on pickup). Called duck-typed. Returns how much
## actually landed, which is less than asked at the cap.
func add_power(amount: int) -> int:
	var before: int = power
	power = clampi(power + amount, 0, max_power)
	return power - before


## Spend power. All-or-nothing, same contract as spend_energy().
func spend_power(amount: int) -> bool:
	if not can_afford_power(amount):
		return false
	power -= amount
	return true


func can_afford_power(amount: int) -> bool:
	return amount <= 0 or power >= amount


## Restore health, clamped to max_hp. Returns how much actually landed, so a heal
## can refuse to pay when it would be wasted.
func heal(amount: int) -> int:
	if amount <= 0 or hp <= 0:
		return 0
	var before: int = hp
	hp = mini(hp + amount, max_hp)
	return hp - before


func is_at_full_health() -> bool:
	return hp >= max_hp


## Hand our transform to an ability or an enemy. Movement, gravity and input are
## all suspended until the SAME claimant calls end_scripted_move().
##
## The claim is EXCLUSIVE and it is owned. With one claimant this looked like a
## plain flag, but the moment there are two — a dash and a Power Dive, or a Power
## Dive and an Ugrehk that swallowed you mid-flight — an unowned flag lets the
## second claimant start driving the same transform, and lets whichever finishes
## first hand control back while the other is still mid-move. Refusing the second
## claim turns that from a silent fight into an ability that simply doesn't fire.
##
## Returns false if someone else already holds the claim; callers must respect it.
## `who` should be the claiming node — passing null still works (it just claims
## anonymously), so an existing caller that doesn't identify itself keeps working.
func begin_scripted_move(who: Object = null) -> bool:
	if _scripted_claimed and _scripted_owner != who:
		return false
	_scripted_claimed = true
	_scripted_owner = who
	_scripted_move = true
	velocity = Vector3.ZERO
	return true


## Return control after a scripted move, dropping any stale momentum.
##
## Ignored if `who` is not the current claimant — you cannot release someone
## else's hold on the player.
func end_scripted_move(who: Object = null) -> void:
	if _scripted_claimed and _scripted_owner != who:
		return
	_scripted_claimed = false
	_scripted_owner = null
	_scripted_move = false
	velocity = Vector3.ZERO
	_knockback_timer = 0.0


## Is anything currently driving our transform?
func is_scripted_move_claimed() -> bool:
	return _scripted_claimed


## Apply damage; at 0 HP, die.
func take_damage(amount: int) -> void:
	if hp <= 0:
		return
	hp = maxi(0, hp - amount)
	_play_hurt_sound()
	# Mirrors Destructible's `hit` signal so a HitReactComponent under the player
	# auto-connects and flashes, with no player-specific wiring.
	hit.emit(amount)
	if hp <= 0:
		_die()


func is_dead() -> bool:
	return hp <= 0


## Fall and stay down: control is locked for good (the restart builds a new
## player), though the camera still turns, and any move in progress is cut short, which puts back the model and
## releases our transform. GameManager restarts the level after `death_hold`.
func _die() -> void:
	_death_frame = Engine.get_physics_frames()
	_lock_control()
	for node: Node in find_children("*", "", true, false):
		if node is PlayerAbility:
			(node as PlayerAbility).set_active(false)
	Events.player_killed.emit()
