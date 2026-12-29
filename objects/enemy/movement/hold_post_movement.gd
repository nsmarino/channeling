extends MovementPattern
class_name HoldPostMovement

## Stand guard: stay where it was placed, facing the way it was placed. If a fight
## pulled it away, it walks back afterwards and turns to face its post again.

## Walk back after being drawn away. Off = stand wherever the fight ended.
@export var return_to_post: bool = true
## Speed of the walk back (world units/sec).
@export var return_speed: float = 3.0
## How close to the post counts as being back.
@export_range(0.1, 2.0, 0.05) var post_radius: float = 0.3
## Name of the NavigationAgent3D child on the enemy.
@export var agent_node_name: StringName = &"NavigationAgent3D"


func compute_velocity(enemy: Node3D, _player: Node3D, _time_active: float, _delta: float) -> Vector3:
	if not return_to_post:
		return Vector3.ZERO
	var home: Transform3D = _home_of(enemy)
	if _flat_distance(enemy.global_position, home.origin) > post_radius:
		var agent := enemy.get_node_or_null(NodePath(String(agent_node_name))) as NavigationAgent3D
		var velocity: Vector3 = _walk_to(enemy, agent, home.origin, return_speed)
		if velocity != Vector3.ZERO:
			return velocity
	# Home: ease round to the placed facing.
	var movement := enemy.get_node_or_null(^"MovementComponent") as MovementComponent
	if movement:
		movement.face_toward(enemy.global_position - home.basis.z)
	return Vector3.ZERO
