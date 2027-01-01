@tool
extends RefCounted

## Tells a baked mesh where its inside corners are, so a shader can soften them.
##
## A flat face has nothing at its corner for a shader to read: every point of a
## wall looks the same to it. This cuts the faces finer near inside corners (wall
## meets floor, wall meets wall) and writes into each vertex's COLOR:
##   rgb = the direction a rounded corner would face there (normal * 0.5 + 0.5)
##   a   = distance to the nearest corner, as a fraction of REACH. 1 = none near.
## A mesh without vertex colours reads as all 1, so live CSG shows no corners.
## The shape itself doesn't change. The terrain shaders are what read it.

## How far from a corner (metres) its distance is known. terrain.gdshader and
## terrain-indoor.gdshader have the same number as CORNER_REACH; change all three.
const REACH: float = 1.5
## Longest edge allowed right at a corner (metres). Edges may get longer further out.
const SPACING: float = 0.6
## Faces that meet at less than this (degrees) count as one surface.
const MIN_ANGLE: float = 20.0
## Points closer than this (metres) are the same point.
const WELD: float = 0.001
## A safety stop: each pass halves edges that are still too long.
const MAX_PASSES: int = 40

var _points: PackedVector3Array = []
var _ids: Dictionary[Vector3i, int] = {}
## Inside corners, each [start, end, a side's normal at both ends, the other's].
var _corners: Array[PackedVector3Array] = []


## Whether `material` is a shader that reads corners.
static func wanted_by(material: Material) -> bool:
	var shaded := material as ShaderMaterial
	if shaded == null or shaded.shader == null:
		return false
	for uniform: Dictionary in shaded.shader.get_shader_uniform_list():
		if uniform.name == "corner_soften":
			return true
	return false


## A copy of `mesh` with its corners marked.
func mark(mesh: ArrayMesh) -> ArrayMesh:
	var surfaces: Array[Array] = []
	for i: int in mesh.get_surface_count():
		surfaces.append(_read_triangles(mesh.surface_get_arrays(i)))
	_find_corners(surfaces)
	var every_corner := PackedInt32Array(range(_corners.size()))
	for triangles: Array in surfaces:
		for triangle: Triangle in triangles:
			triangle.corners = _corners_near(triangle, every_corner)
	_subdivide(surfaces)

	var marked := ArrayMesh.new()
	for i: int in surfaces.size():
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for triangle: Triangle in surfaces[i]:
			for k: int in 3:
				var point: Vector3 = _points[triangle.ids[k]]
				tool.set_normal(triangle.normals[k])
				tool.set_uv(triangle.uvs[k])
				tool.set_color(_describe(point, triangle.normals[k], triangle.corners))
				tool.add_vertex(point)
		tool.index()
		tool.generate_tangents()
		tool.set_material(mesh.surface_get_material(i))
		tool.commit(marked)
	return marked


class Triangle:
	var ids: PackedInt32Array
	var normals: PackedVector3Array
	var uvs: PackedVector2Array
	## Which of _corners are within REACH. A piece only looks through its parent's.
	var corners: PackedInt32Array = []
	## Short enough all round, so there is no need to measure it again.
	var fine: bool = false


	func _init(p_ids: PackedInt32Array, p_normals: PackedVector3Array,
			p_uvs: PackedVector2Array) -> void:
		ids = p_ids
		normals = p_normals
		uvs = p_uvs


func _read_triangles(arrays: Array) -> Array:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = []
	if arrays[Mesh.ARRAY_TEX_UV] != null:
		uvs = arrays[Mesh.ARRAY_TEX_UV]
	else:
		uvs.resize(vertices.size())
	var index: PackedInt32Array = []
	if arrays[Mesh.ARRAY_INDEX] != null:
		index = arrays[Mesh.ARRAY_INDEX]
	else:
		index = PackedInt32Array(range(vertices.size()))

	var triangles: Array = []
	for t: int in range(0, index.size(), 3):
		var a: int = index[t]
		var b: int = index[t + 1]
		var c: int = index[t + 2]
		var ids: PackedInt32Array = [
			_point_id(vertices[a]), _point_id(vertices[b]), _point_id(vertices[c])]
		if ids[0] == ids[1] or ids[1] == ids[2] or ids[2] == ids[0]:
			continue
		triangles.append(Triangle.new(ids, [normals[a], normals[b], normals[c]],
				[uvs[a], uvs[b], uvs[c]]))
	return triangles


func _point_id(point: Vector3) -> int:
	var key := Vector3i((point / WELD).round())
	if not _ids.has(key):
		_ids[key] = _points.size()
		_points.append(point)
	return _ids[key]


func _corners_near(triangle: Triangle, among: PackedInt32Array) -> PackedInt32Array:
	var box := AABB(_points[triangle.ids[0]], Vector3.ZERO)
	box = box.expand(_points[triangle.ids[1]]).expand(_points[triangle.ids[2]])
	box = box.grow(REACH + WELD)
	var near: PackedInt32Array = []
	for i: int in among:
		if box.intersects_segment(_corners[i][0], _corners[i][1]) != null:
			near.append(i)
	return near


static func _edge_key(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


## An inside corner is an edge where each face rises in front of the other.
func _find_corners(surfaces: Array[Array]) -> void:
	_corners.clear()
	# Edge → [triangle, index of its corner opposite the edge, …]
	var sides: Dictionary[Vector2i, Array] = {}
	for triangles: Array in surfaces:
		for triangle: Triangle in triangles:
			for k: int in 3:
				var key: Vector2i = _edge_key(triangle.ids[k], triangle.ids[(k + 1) % 3])
				if not sides.has(key):
					sides[key] = []
				sides[key].append_array([triangle, (k + 2) % 3])

	for key: Vector2i in sides:
		var pair: Array = sides[key]
		if pair.size() != 4:
			continue
		var one: Triangle = pair[0]
		var two: Triangle = pair[2]
		var start: Vector3 = _points[key.x]
		var normal_one: Vector3 = _face_normal(one)
		var normal_two: Vector3 = _face_normal(two)
		if normal_one.dot(normal_two) > cos(deg_to_rad(MIN_ANGLE)):
			continue
		if normal_one.dot(_points[two.ids[pair[3]]] - start) <= WELD:
			continue
		_corners.append(PackedVector3Array([start, _points[key.y],
				_normal_at(one, key.x), _normal_at(one, key.y),
				_normal_at(two, key.x), _normal_at(two, key.y)]))


func _face_normal(triangle: Triangle) -> Vector3:
	var a: Vector3 = _points[triangle.ids[0]]
	var normal: Vector3 = (_points[triangle.ids[1]] - a).cross(
			_points[triangle.ids[2]] - a).normalized()
	var facing: Vector3 = triangle.normals[0] + triangle.normals[1] + triangle.normals[2]
	return normal if normal.dot(facing) >= 0.0 else -normal


func _normal_at(triangle: Triangle, id: int) -> Vector3:
	return triangle.normals[triangle.ids.find(id)]


## Cuts triangles near corners until they are fine enough. Only the longest edge
## of each is marked, which keeps slivers from multiplying. A marked edge is cut in
## the triangles on both sides of it, so no gaps open.
func _subdivide(surfaces: Array[Array]) -> void:
	# Edge → whether it is too long where it lies.
	var checked: Dictionary[Vector2i, bool] = {}
	for _pass: int in MAX_PASSES:
		var cuts: Dictionary[Vector2i, int] = {}
		for triangles: Array in surfaces:
			for triangle: Triangle in triangles:
				if not triangle.fine and _is_coarse(triangle, checked):
					var key: Vector2i = _longest_edge(triangle)
					if not cuts.has(key):
						cuts[key] = _point_id((_points[key.x] + _points[key.y]) * 0.5)
		if cuts.is_empty():
			return
		for triangles: Array in surfaces:
			var next: Array = []
			for triangle: Triangle in triangles:
				_split(triangle, cuts, next)
			triangles.assign(next)


func _is_coarse(triangle: Triangle, checked: Dictionary[Vector2i, bool]) -> bool:
	for k: int in 3:
		var key: Vector2i = _edge_key(triangle.ids[k], triangle.ids[(k + 1) % 3])
		if not checked.has(key):
			checked[key] = _is_too_long(_points[key.x], _points[key.y], triangle.corners)
		if checked[key]:
			return true
	triangle.fine = true
	return false


func _longest_edge(triangle: Triangle) -> Vector2i:
	var longest := Vector2i.ZERO
	var length: float = -1.0
	for k: int in 3:
		var key: Vector2i = _edge_key(triangle.ids[k], triangle.ids[(k + 1) % 3])
		var this_length: float = _points[key.x].distance_squared_to(_points[key.y])
		if this_length > length:
			length = this_length
			longest = key
	return longest


func _is_too_long(a: Vector3, b: Vector3, corners: PackedInt32Array) -> bool:
	var length: float = a.distance_to(b)
	if length <= SPACING:
		return false
	for i: int in corners:
		var corner: PackedVector3Array = _corners[i]
		var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
				a, b, corner[0], corner[1])
		var distance: float = near[0].distance_to(near[1])
		if distance < REACH and length > SPACING + distance:
			return true
	return false


func _split(triangle: Triangle, cuts: Dictionary[Vector2i, int], into: Array) -> void:
	var ids: PackedInt32Array = triangle.ids.duplicate()
	var normals: PackedVector3Array = triangle.normals.duplicate()
	var uvs: PackedVector2Array = triangle.uvs.duplicate()
	var cut: Array[bool] = []
	# Corners are 0-2; the middle of the edge from corner k is 3 + k.
	for k: int in 3:
		var n: int = (k + 1) % 3
		var key: Vector2i = _edge_key(triangle.ids[k], triangle.ids[n])
		cut.append(cuts.has(key))
		ids.append(cuts.get(key, -1))
		normals.append((triangle.normals[k] + triangle.normals[n]).normalized())
		uvs.append((triangle.uvs[k] + triangle.uvs[n]) * 0.5)

	var pieces: Array[PackedInt32Array] = []
	match cut.count(true):
		0:
			into.append(triangle)
			return
		1:
			var k: int = cut.find(true)
			pieces = [[k, 3 + k, (k + 2) % 3], [3 + k, (k + 1) % 3, (k + 2) % 3]]
		2:
			# `k` is the whole edge; the corner opposite it is cut off, and the
			# four-sided rest is split along its shorter diagonal.
			var k: int = cut.find(false)
			var n: int = (k + 1) % 3
			var o: int = (k + 2) % 3
			pieces = [[3 + n, o, 3 + o]]
			if _points[ids[k]].distance_squared_to(_points[ids[3 + n]]) \
					< _points[ids[n]].distance_squared_to(_points[ids[3 + o]]):
				pieces.append_array([[k, n, 3 + n], [k, 3 + n, 3 + o]])
			else:
				pieces.append_array([[k, n, 3 + o], [n, 3 + n, 3 + o]])
		3:
			pieces = [[0, 3, 5], [3, 1, 4], [5, 4, 2], [3, 4, 5]]
	for piece: PackedInt32Array in pieces:
		var child := Triangle.new(
				[ids[piece[0]], ids[piece[1]], ids[piece[2]]],
				[normals[piece[0]], normals[piece[1]], normals[piece[2]]],
				[uvs[piece[0]], uvs[piece[1]], uvs[piece[2]]])
		child.corners = _corners_near(child, triangle.corners)
		into.append(child)


## The COLOR for a vertex at `point` on a face pointing along `normal`.
func _describe(point: Vector3, normal: Vector3, corners: PackedInt32Array) -> Color:
	var nearest: float = REACH
	# The faces this one meets, as matching arrays of direction and pull.
	var others: PackedVector3Array = []
	var pulls: PackedFloat32Array = []
	for c: int in corners:
		var corner: PackedVector3Array = _corners[c]
		var along: Vector3 = corner[1] - corner[0]
		var t: float = clampf((point - corner[0]).dot(along) / along.length_squared(), 0.0, 1.0)
		var offset: Vector3 = point - (corner[0] + along * t)
		var distance: float = offset.length()
		if distance >= REACH:
			continue
		var one: Vector3 = corner[2].lerp(corner[3], t).normalized()
		var two: Vector3 = corner[4].lerp(corner[5], t).normalized()
		var mine: Vector3 = one
		var other: Vector3 = two
		if normal.dot(two) > normal.dot(one):
			mine = two
			other = one
		# Only corners of this very surface: not the far side of a thin wall, nor
		# the next step down.
		if normal.dot(mine) < 0.7 or absf(offset.dot(normal)) > 0.02 + distance * 0.35:
			continue
		nearest = minf(nearest, distance)
		var pull: float = pow(1.0 - distance / REACH, 2.0)
		var known: bool = false
		for i: int in others.size():
			if others[i].dot(other) > 0.9:
				known = true
				if pull > pulls[i]:
					pulls[i] = pull
					others[i] = other
				break
		if not known:
			others.append(other)
			pulls.append(pull)

	var facing: Vector3 = normal
	if not pulls.is_empty():
		var strongest: float = 0.0
		for pull: float in pulls:
			strongest = maxf(strongest, pull)
		if strongest > 0.0:
			for i: int in others.size():
				facing += others[i] * (pulls[i] / strongest)
	facing = facing.normalized() * 0.5 + Vector3.ONE * 0.5
	return Color(facing.x, facing.y, facing.z, nearest / REACH)
