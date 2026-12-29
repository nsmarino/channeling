extends Resource
class_name MovementPattern

## Base class for what a creature does with itself when nothing else is steering
## it: a MovementComponent owns one and asks it for a velocity each physics frame.
## Knockback and the brain (chasing, attacks) both outrank it, so in practice a
## pattern is IDLE behaviour — wandering, patrolling, holding a post.
##
## A pattern is a resource, so one .tres is shared by every creature using it.
## Keep it stateless, or override keeps_state().


## Return the desired world-space velocity for this frame.
## - enemy: the body being driven
## - player: the player node (may be null)
## - time_active: seconds since the creature activated
## - delta: physics frame delta
func compute_velocity(_enemy: Node3D, _player: Node3D, _time_active: float, _delta: float) -> Vector3:
	return Vector3.ZERO


## Override to return true if this pattern remembers anything between frames. Each
## creature then gets its own copy instead of sharing the resource.
func keeps_state() -> bool:
	return false


## Where the creature lives: its position and facing when it woke up.
func _home_of(enemy: Node3D) -> Transform3D:
	return (enemy as Enemy).home_transform if enemy is Enemy else enemy.global_transform


## Velocity along the navmesh toward a world point. Zero until the navigation map
## has synced (before that every query answers the world origin), or when the point
## can't be reached. The caller decides when it is close enough to stop.
func _walk_to(enemy: Node3D, agent: NavigationAgent3D, point: Vector3, speed: float) -> Vector3:
	if not _nav_ready(agent):
		return Vector3.ZERO
	# The brain shares this agent, so the target may have been changed by a chase.
	if agent.target_position.distance_squared_to(point) > 0.01:
		agent.target_position = point
	if agent.is_navigation_finished():
		# The agent calls it done about a metre short; go straight from there.
		var rest: Vector3 = point - enemy.global_position
		rest.y = 0.0
		return rest.limit_length(1.0) * speed if rest.length() < 1.5 else Vector3.ZERO
	var to_next: Vector3 = agent.get_next_path_position() - enemy.global_position
	to_next.y = 0.0  # height comes from MovementComponent
	return to_next.normalized() * speed


func _nav_ready(agent: NavigationAgent3D) -> bool:
	if agent == null:
		return false
	var map: RID = agent.get_navigation_map()
	return map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
