@tool
extends RefCounted

## Turns a scene's CSG into a scene of plain meshes and collision.
##
## Every top-level CSG node (a CSGCombiner3D, usually) becomes one piece: a
## StaticBody3D holding a mesh and its collision, or a lone MeshInstance3D if the
## CSG has Use Collision off. Pieces keep their place, material override,
## collision layers and groups. Nothing else in the scene is copied, so lights,
## spawns and props can sit beside the CSG.
##
## The result is one binary scene with the meshes inside it, rewritten whole by
## each bake. Its path stays the same, so levels that instance it follow along.
## Don't edit it: the next bake overwrites it.
##
## Pieces whose material reads corners (terrain.gdshader) also get them marked; see
## csg_corners.gd.

## Marks a scene as ours to overwrite, and says what it was baked from.
const SOURCE_META: StringName = &"csg_bake_source"

const CsgCorners: GDScript = preload("csg_corners.gd")


## "res://levels/cave_csg.tscn" → "res://levels/cave_csg_baked.scn".
static func baked_path(scene_path: String) -> String:
	return scene_path.get_basename() + "_baked.scn"


## Bakes the visible CSG under `root` and saves it to `path`. Returns `error`
## (empty when it worked), `warnings`, `pieces` and `triangles`.
static func bake(root: Node, path: String, lightmap_uvs: bool = false) -> Dictionary:
	var result: Dictionary = {
		"error": "", "warnings": [] as Array[String], "pieces": 0, "triangles": 0}
	if root.has_meta(SOURCE_META):
		result.error = "this scene is itself a bake. Open %s instead." % root.get_meta(SOURCE_META)
		return result
	if ResourceLoader.exists(path) and not _is_our_bake(path):
		result.error = "%s exists and isn't a CSG bake, so it was left alone." % path.get_file()
		return result

	var baked := Node3D.new()
	baked.name = String(root.name) + "Baked"
	baked.set_meta(SOURCE_META, root.scene_file_path)
	var to_root := Transform3D.IDENTITY
	if root is Node3D:
		to_root = (root as Node3D).global_transform.affine_inverse()
	for csg: CSGShape3D in _find_csg_roots(root):
		if not csg.is_visible_in_tree():
			result.warnings.append("%s is hidden, so it was left out." % csg.name)
			continue
		_bake_piece(csg, to_root * csg.global_transform, baked, lightmap_uvs, result)

	if result.pieces == 0:
		result.error = "no visible CSG with any geometry in this scene."
	else:
		var packed := PackedScene.new()
		var err: Error = packed.pack(baked)
		if err == OK:
			err = ResourceSaver.save(packed, path, ResourceSaver.FLAG_COMPRESS)
		if err != OK:
			result.error = "couldn't save %s (%s)." % [path.get_file(), error_string(err)]
		else:
			# Anything loading it from now on gets this one, not the last bake.
			packed.take_over_path(path)
	baked.free()
	return result


static func _is_our_bake(path: String) -> bool:
	var scene := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if scene == null:
		return false
	var state: SceneState = scene.get_state()
	for i: int in state.get_node_property_count(0):
		if state.get_node_property_name(0, i) == StringName("metadata/" + SOURCE_META):
			return true
	return false


## The CSG nodes no other CSG is combining.
static func _find_csg_roots(node: Node) -> Array[CSGShape3D]:
	var found: Array[CSGShape3D] = []
	if node is CSGShape3D and (node as CSGShape3D).is_root_shape():
		found.append(node as CSGShape3D)
	for child: Node in node.get_children():
		found.append_array(_find_csg_roots(child))
	return found


static func _bake_piece(csg: CSGShape3D, place: Transform3D, baked: Node3D,
		lightmap_uvs: bool, result: Dictionary) -> void:
	var source: ArrayMesh = csg.bake_static_mesh()
	if source == null or source.get_surface_count() == 0:
		result.warnings.append("%s has no geometry, so it was left out." % csg.name)
		return

	# A scaled physics body misbehaves, so scale goes into the vertices and the
	# node keeps only position and rotation.
	var turn: Basis = place.basis.orthonormalized()
	var stretch: Basis = turn.inverse() * place.basis
	if place.basis.determinant() < 0.0:
		result.warnings.append("%s is mirrored by a negative scale; its faces may be inside out." % csg.name)
	var mesh: ArrayMesh = _tidy_mesh(source, stretch)
	# Collision keeps the plain mesh: the extra triangles are only for the shader.
	var faces: PackedVector3Array = mesh.get_faces()
	if _reads_corners(csg, mesh):
		mesh = CsgCorners.new().mark(mesh)
	if lightmap_uvs:
		var err: Error = mesh.lightmap_unwrap(Transform3D(turn, place.origin), 0.2)
		if err != OK:
			result.warnings.append("%s: couldn't unwrap lightmap UVs (%s)." % [csg.name, error_string(err)])

	var view := MeshInstance3D.new()
	view.mesh = mesh
	# CSG shapes under a combiner show its override; so must the mesh.
	view.material_override = csg.material_override
	view.material_overlay = csg.material_overlay
	view.layers = csg.layers
	view.cast_shadow = csg.cast_shadow
	view.gi_mode = csg.gi_mode
	view.transparency = csg.transparency
	view.visibility_range_begin = csg.visibility_range_begin
	view.visibility_range_begin_margin = csg.visibility_range_begin_margin
	view.visibility_range_end = csg.visibility_range_end
	view.visibility_range_end_margin = csg.visibility_range_end_margin
	view.visibility_range_fade_mode = csg.visibility_range_fade_mode

	var piece: Node3D = view
	if csg.use_collision:
		var body := StaticBody3D.new()
		body.collision_layer = csg.collision_layer
		body.collision_mask = csg.collision_mask
		body.collision_priority = csg.collision_priority
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		view.name = "Mesh"
		collision.name = "Collision"
		body.add_child(view)
		body.add_child(collision)
		piece = body
	else:
		result.warnings.append("%s has Use Collision off, so the player will fall through it." % csg.name)

	piece.name = csg.name
	piece.transform = Transform3D(turn, place.origin)
	for group: StringName in csg.get_groups():
		if not String(group).begins_with("_"):
			piece.add_to_group(group, true)
	baked.add_child(piece, true)
	piece.owner = baked
	for child: Node in piece.get_children():
		child.owner = baked

	result.pieces += 1
	for i: int in mesh.get_surface_count():
		result.triangles += mesh.surface_get_array_index_len(i) / 3


static func _reads_corners(csg: CSGShape3D, mesh: ArrayMesh) -> bool:
	if csg.material_override != null:
		return CsgCorners.wanted_by(csg.material_override)
	for i: int in mesh.get_surface_count():
		if CsgCorners.wanted_by(mesh.surface_get_material(i)):
			return true
	return false


## The same mesh with `stretch` applied and shared vertices merged, which CSG
## leaves as three per triangle.
static func _tidy_mesh(source: ArrayMesh, stretch: Basis) -> ArrayMesh:
	var stretched: bool = not stretch.is_equal_approx(Basis.IDENTITY)
	var normal_basis: Basis = stretch.inverse().transposed() if stretched else stretch
	var mesh := ArrayMesh.new()
	for i: int in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(i)
		if stretched:
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for v: int in vertices.size():
				vertices[v] = stretch * vertices[v]
				normals[v] = (normal_basis * normals[v]).normalized()
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
		var tool := SurfaceTool.new()
		tool.create_from_arrays(arrays)
		tool.index()
		tool.set_material(source.surface_get_material(i))
		tool.commit(mesh)
	return mesh
