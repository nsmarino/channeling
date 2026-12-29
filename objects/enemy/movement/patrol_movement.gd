extends MovementPattern
class_name PatrolMovement

## Walk a route drawn in the level: the Path3D named by the enemy's `patrol_path`.
## A closed curve (or one whose ends meet) is walked round and round; an open one
## there and back, pausing at each end.
##
## Joins the route at its nearest point, both at the start and after a fight, so
## several creatures can share one path. On the route it follows the drawn line
## exactly; only getting back to it uses the navmesh. Draw it on walkable ground —
## it warns if part of the route isn't.

## Walking speed (world units/sec). 3 matches the Manicoppo's stride.
@export var speed: float = 3.0
## Seconds to stand at each end of an open route.
@export var pause_at_ends: float = 1.5
## Name of the NavigationAgent3D child on the enemy.
@export var agent_node_name: StringName = &"NavigationAgent3D"

## How far ahead on the route it aims. Bigger cuts corners.
const LEAD: float = 0.5
## Further than this from the route = drawn away; walk back over the navmesh.
const LOST_DISTANCE: float = 2.0
## How far the route may sit from the navmesh before it warns.
const OFF_MESH: float = 0.75

var _offset: float = 0.0
var _direction: float = 1.0
var _pause: float = 0.0
var _joining: bool = true
var _placed: bool = false
var _checked: bool = false


func keeps_state() -> bool:
	return true


func compute_velocity(enemy: Node3D, _player: Node3D, _time_active: float, delta: float) -> Vector3:
	var path: Path3D = (enemy as Enemy).get_patrol_path() if enemy is Enemy else null
	if path == null or path.curve == null or path.curve.get_baked_length() < 0.5:
		return Vector3.ZERO
	var agent := enemy.get_node_or_null(NodePath(String(agent_node_name))) as NavigationAgent3D
	if not _nav_ready(agent):
		return Vector3.ZERO
	var curve: Curve3D = path.curve
	if not _checked:
		_checked = true
		_warn_if_off_mesh(enemy, path, agent.get_navigation_map())

	var here: Vector3 = enemy.global_position
	var target: Vector3 = path.to_global(curve.sample_baked(_offset))
	if not _placed or (not _joining and _flat_distance(here, target) > LOST_DISTANCE):
		_placed = true
		_joining = true
		_pause = 0.0
		_offset = curve.get_closest_offset(path.to_local(here))
		target = path.to_global(curve.sample_baked(_offset))

	if _joining:
		if _flat_distance(here, target) > LEAD:
			var back: Vector3 = _walk_to(enemy, agent, target, speed)
			if back != Vector3.ZERO:
				return back
		_joining = false

	if _pause > 0.0:
		_pause -= delta
		return Vector3.ZERO

	# Keep the aim point LEAD metres ahead, walking it along the curve.
	var length: float = curve.get_baked_length()
	var loops: bool = _is_loop(curve)
	if _flat_distance(here, target) < LEAD:
		_offset += _direction * speed * 2.0 * delta
		_offset = fposmod(_offset, length) if loops else clampf(_offset, 0.0, length)
		target = path.to_global(curve.sample_baked(_offset))

	var step: Vector3 = target - here
	step.y = 0.0
	var at_end: bool = not loops and (_offset >= length if _direction > 0.0 else _offset <= 0.0)
	if at_end and step.length() < 0.1:
		_direction = -_direction
		_pause = pause_at_ends
		return Vector3.ZERO
	return step.normalized() * minf(speed, step.length() / maxf(delta, 0.0001))


func _is_loop(curve: Curve3D) -> bool:
	if curve.closed:
		return true
	return curve.point_count > 2 and curve.get_point_position(0).distance_to(
			curve.get_point_position(curve.point_count - 1)) < 0.5


func _warn_if_off_mesh(enemy: Node3D, path: Path3D, map: RID) -> void:
	var length: float = path.curve.get_baked_length()
	for i: int in int(length) + 1:
		var point: Vector3 = path.to_global(path.curve.sample_baked(float(i)))
		var surface: Vector3 = NavigationServer3D.map_get_closest_point(map, point)
		if _flat_distance(point, surface) > OFF_MESH or absf(point.y - surface.y) > 2.0:
			push_warning("[Patrol] %s: route '%s' leaves the navmesh near %s." % [
					String(enemy.name), String(path.name), str(point.snappedf(0.1))])
			return
