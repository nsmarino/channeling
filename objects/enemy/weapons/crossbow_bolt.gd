extends Area3D
class_name CrossbowBolt

## A bolt that flies dead straight until it hits something.
##
## No gravity and no homing: where it was aimed is where it goes, so a sidestep
## beats it. The `Sweep` ShapeCast3D covers the whole step each physics frame, so
## a fast bolt can't skip through a thin wall. Its collision mask decides what
## stops the bolt (player, environment, set_dressing); its radius is how close a
## near miss counts as a hit.
##
## Whoever fires it calls `launch()`; ShootAction passes the speed, damage and
## knockback, so those are tuned on the action.

## Seconds before a bolt that hit nothing disappears.
@export var lifetime: float = 4.0

var _velocity: Vector3 = Vector3.ZERO
var _damage: int = 0
var _knockback: float = 0.0
var _knockback_up: float = 0.0
var _knockback_duration: float = 0.0
var _age: float = 0.0
var _flying: bool = false

@onready var _sweep: ShapeCast3D = $Sweep
@onready var _mesh: Node3D = $Mesh
@onready var _trail: Trail3D = $Trail


func _ready() -> void:
	set_physics_process(_flying)


## Place the bolt at `origin` and send it off. Call once it is in the tree.
func launch(origin: Vector3, direction: Vector3, speed: float, damage: int,
		knockback: float = 0.0, knockback_up: float = 0.0, knockback_duration: float = 0.0) -> void:
	var dir: Vector3 = direction.normalized()
	var up: Vector3 = Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	global_transform = Transform3D(Basis.looking_at(dir, up), origin)
	_velocity = dir * speed
	_damage = damage
	_knockback = knockback
	_knockback_up = knockback_up
	_knockback_duration = knockback_duration
	_flying = true
	# Only now: a trail already emitting would draw a streak from the world origin.
	_trail.emitting = true
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		_finish()
		return

	var step: float = _velocity.length() * delta
	_sweep.target_position = Vector3(0.0, 0.0, -step)
	_sweep.force_shapecast_update()
	if not _sweep.is_colliding():
		global_position += _velocity * delta
		return

	global_position += _velocity * delta * _sweep.get_closest_collision_safe_fraction()
	for i: int in _sweep.get_collision_count():
		var body: Node = _sweep.get_collider(i) as Node
		if body and body.is_in_group("player"):
			_strike(body)
			break
	_finish()


func _strike(body: Node) -> void:
	if _damage > 0 and body.has_method("take_damage"):
		body.call("take_damage", _damage)
	if _knockback > 0.0 and body.has_method("apply_knockback"):
		var push := Vector3(_velocity.x, 0.0, _velocity.z).normalized()
		body.call("apply_knockback", push * _knockback + Vector3.UP * _knockback_up, _knockback_duration)


## Stop and hide, but stay alive until the trail has faded.
func _finish() -> void:
	set_physics_process(false)
	_mesh.hide()
	_trail.emitting = false
	set_deferred(&"monitorable", false)
	get_tree().create_timer(_trail.lifetime).timeout.connect(queue_free)
