extends PlayerAbility
class_name TossExplosiveAbility

## Slotted ability: lob an ExplosiveOrb out in front of the player, the way a
## creature pops out a PowerDrop, which detonates when its fuse runs out.
##
## Instant: it spawns the orb and is done, so it never claims the body and the
## player keeps moving. The orb's own tuning (fuse, damage, radius) lives on
## ExplosiveOrb.tscn; this node tunes only the throw.
##
## Costs come from PlayerAbility (`power_cost`, `energy_cost`, `cooldown`), set in
## TossExplosive.tscn.

## Orb to throw.
@export var orb_scene: PackedScene = preload("res://objects/abilities/toss_explosive/ExplosiveOrb.tscn")

@export_group("Toss")
## Horizontal speed along the aim direction.
@export_range(0.0, 30.0, 0.5) var toss_forward: float = 7.0
## Upward speed of the lob.
@export_range(0.0, 20.0, 0.5) var toss_up: float = 4.0
## Share of the player's own horizontal velocity added to the throw (0 = none,
## 1 = all), so a toss on the run doesn't land behind you.
@export_range(0.0, 1.0, 0.05) var inherit_velocity: float = 0.5
## Spawn point above the player's feet.
@export_range(0.0, 3.0, 0.05) var spawn_height: float = 1.2
## Spawn point ahead of the player along the aim.
@export_range(0.0, 2.0, 0.05) var spawn_forward: float = 0.6

@export_group("Aim")
## Off = throw where the MODEL faces (the spec). On = throw along the camera's
## flattened heading, like the Power Slam.
@export var aim_with_camera: bool = false
## Needs `aim_with_camera`. On = the camera's pitch tilts the throw too: look up
## for a higher, steeper lob, down for a flat, fast throw at the ground. A level camera
## throws exactly as with this off.
@export var aim_vertical: bool = false
## How much of the camera's pitch the throw takes (1 = all of it, 0.5 = half).
@export_range(0.0, 1.5, 0.05) var vertical_aim_strength: float = 1.0
## Relative to the player's root.
@export var model_node: NodePath = ^"Model"
## Relative to the player's root.
@export var camera_node: NodePath = ^"CameraPivot/SpringArm3D/Camera3D"

@export_group("Sound")
## Played at the throw. Empty = silent.
@export var toss_sound: AudioStream = preload("res://assets/sounds/whoosh.wav")
@export var toss_volume_db: float = 0.0
@export_range(0.0, 0.5, 0.01) var toss_pitch_variation: float = 0.1

var _model: Node3D = null
var _camera: Node3D = null


func _setup() -> void:
	super._setup()
	_model = player_node(model_node) as Node3D
	_camera = player_node(camera_node) as Node3D


func _can_activate() -> bool:
	return orb_scene != null and get_tree().current_scene != null


func _activate() -> void:
	var world: Node = get_tree().current_scene
	var orb := orb_scene.instantiate() as Node3D
	if orb == null:
		push_warning("[TossExplosive] orb_scene does not instance a Node3D.")
		return
	var forward: Vector3 = _aim_forward()
	world.add_child(orb)
	orb.global_position = body.global_position + Vector3.UP * spawn_height + forward * spawn_forward

	var carry: Vector3 = body.velocity
	carry.y = 0.0
	var lob: Vector3 = forward * toss_forward + Vector3.UP * toss_up
	var pitch: float = _aim_pitch()
	if pitch != 0.0:
		# Tilt the whole lob about the sideways axis, so its shape is kept.
		lob = lob.rotated(forward.cross(Vector3.UP).normalized(), pitch)
	var impulse: Vector3 = lob + carry * inherit_velocity
	if orb.has_method("launch"):
		orb.call("launch", impulse)
	Sfx.play_at(self, toss_sound, orb.global_position, toss_volume_db, toss_pitch_variation)


## Flattened throw direction: the model's -Z, or the camera's if `aim_with_camera`.
func _aim_forward() -> Vector3:
	var source: Node3D = _camera if aim_with_camera and _camera else _model
	if source:
		var forward: Vector3 = -source.global_transform.basis.z
		forward.y = 0.0
		if forward.length_squared() > 0.0001:
			return forward.normalized()
	return Vector3.FORWARD


## Camera pitch for the throw, in radians (positive = up), or 0 when the aim is flat.
func _aim_pitch() -> float:
	if not (aim_with_camera and aim_vertical and _camera):
		return 0.0
	var look: Vector3 = -_camera.global_transform.basis.z
	var horizontal: float = Vector2(look.x, look.z).length()
	return atan2(look.y, horizontal) * vertical_aim_strength
