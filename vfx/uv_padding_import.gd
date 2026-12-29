@tool
extends EditorScenePostImport

## Removes pale hairlines along a painted model's UV seams.
##
## Turn it on per model: select the .glb, Import dock › Import Script › this
## file, then Reimport.
##
## The cause: a baked texture is only painted a few pixels past each UV island,
## and beyond that is blank (near-white from Ucupaint). Seen from a distance or
## at a shallow angle, Godot reads a smaller mipmap of the texture, where that
## blank is averaged into the island's edge. This fills everything outside the
## islands with the nearest painted colour, so there is no blank left to bleed.
##
## The filled texture is stored inside the imported model. The .png next to the
## .glb is never changed, and re-exporting from Blender refreshes everything.
##
## Fills the albedo and emission textures. A texture whose UVs leave the 0-1
## square tiles, so it is left alone. The result is compressed for desktop GPUs
## (S3TC) only; a mobile or web export would need another format.

const SLOTS: Array[BaseMaterial3D.TextureParam] = [
	BaseMaterial3D.TEXTURE_ALBEDO,
	BaseMaterial3D.TEXTURE_EMISSION,
]

## How far UVs may stray past 0-1 (export rounding) before they count as tiling.
const UV_TOLERANCE: float = 0.01


func _post_import(scene: Node) -> Object:
	# Everything that uses a texture has to be known before filling it: several
	# meshes can share one, each covering a different part.
	var uvs: Dictionary[Texture2D, PackedVector2Array] = {}
	var materials: Array[BaseMaterial3D] = []
	for mi: MeshInstance3D in _mesh_instances(scene):
		for i: int in mi.mesh.get_surface_count():
			var mat: BaseMaterial3D = mi.mesh.surface_get_material(i) as BaseMaterial3D
			if mat == null:
				continue
			if not materials.has(mat):
				materials.append(mat)
			var corners: PackedVector2Array = _triangle_uvs(mi.mesh, i)
			var on_surface: Array[Texture2D] = []
			for slot: BaseMaterial3D.TextureParam in SLOTS:
				var tex: Texture2D = mat.get_texture(slot)
				if tex and not on_surface.has(tex):
					on_surface.append(tex)
			for tex: Texture2D in on_surface:
				var all: PackedVector2Array = uvs.get(tex, PackedVector2Array())
				all.append_array(corners)
				uvs[tex] = all

	var filled: Dictionary[Texture2D, Texture2D] = {}
	for tex: Texture2D in uvs:
		var result: Texture2D = _fill(tex, uvs[tex])
		if result:
			filled[tex] = result

	for mat: BaseMaterial3D in materials:
		for slot: BaseMaterial3D.TextureParam in SLOTS:
			var tex: Texture2D = mat.get_texture(slot)
			if tex and filled.has(tex):
				mat.set_texture(slot, filled[tex])
	return scene


## The filled copy of [param tex], or null to leave it as it is.
func _fill(tex: Texture2D, corners: PackedVector2Array) -> Texture2D:
	var label: String = "UV padding (%s, %s)" % [get_source_file().get_file(), tex.resource_path.get_file()]
	if corners.is_empty():
		return null
	for uv: Vector2 in corners:
		if minf(uv.x, uv.y) < -UV_TOLERANCE or maxf(uv.x, uv.y) > 1.0 + UV_TOLERANCE:
			print("%s: skipped, its UVs leave the 0-1 square (a tiling texture)." % label)
			return null

	var img: Image = _source_image(tex)
	if img == null or img.is_empty():
		push_warning("%s: skipped, could not read the texture." % label)
		return null
	var has_alpha: bool = img.detect_alpha() != Image.ALPHA_NONE
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)

	var size: Vector2i = img.get_size()
	var covered: PackedByteArray = _coverage(corners, size)
	# RGBA8 read as one int per pixel, so a pixel copies in one go.
	var pixels: PackedInt32Array = img.get_data().to_int32_array()
	_spread(pixels, covered, size)

	var out: Image = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, pixels.to_byte_array())
	if not has_alpha:
		out.convert(Image.FORMAT_RGB8)
	out.generate_mipmaps()
	# S3TC works in 4x4 blocks; an odd-sized texture stays uncompressed.
	if size.x % 4 == 0 and size.y % 4 == 0:
		var err: Error = out.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
		if err != OK:
			push_warning("%s: could not compress (error %d), stored uncompressed." % [label, err])
	var result: ImageTexture = ImageTexture.create_from_image(out)
	result.resource_name = tex.resource_path.get_file().get_basename()
	print("%s: filled." % label)
	return result


## The original .png where there is one, as the imported texture has already
## been through lossy compression.
func _source_image(tex: Texture2D) -> Image:
	var path: String = tex.resource_path
	if path.get_extension().to_lower() in ["png", "jpg", "jpeg", "webp"] and FileAccess.file_exists(path):
		var from_file: Image = Image.new()
		if from_file.load(ProjectSettings.globalize_path(path)) == OK:
			return from_file
	var img: Image = tex.get_image()
	if img and img.is_compressed() and img.decompress() != OK:
		return null
	return img


## One byte per pixel: 1 where a triangle covers the pixel's centre.
func _coverage(corners: PackedVector2Array, size: Vector2i) -> PackedByteArray:
	var covered: PackedByteArray = PackedByteArray()
	covered.resize(size.x * size.y)
	var scale: Vector2 = Vector2(size)
	for t: int in range(0, corners.size() - 2, 3):
		var tri: Array[Vector2] = [corners[t] * scale, corners[t + 1] * scale, corners[t + 2] * scale]
		var top: float = minf(tri[0].y, minf(tri[1].y, tri[2].y))
		var bottom: float = maxf(tri[0].y, maxf(tri[1].y, tri[2].y))
		var hit: bool = false
		for y: int in range(maxi(0, ceili(top - 0.5)), mini(size.y - 1, floori(bottom - 0.5)) + 1):
			# Where this row of pixel centres enters and leaves the triangle.
			var row: float = y + 0.5
			var left: float = INF
			var right: float = -INF
			for e: int in 3:
				var a: Vector2 = tri[e]
				var b: Vector2 = tri[(e + 1) % 3]
				if a.y == b.y or row < minf(a.y, b.y) or row > maxf(a.y, b.y):
					continue
				var x: float = a.x + (b.x - a.x) * (row - a.y) / (b.y - a.y)
				left = minf(left, x)
				right = maxf(right, x)
			if left > right:
				continue
			for x: int in range(maxi(0, ceili(left - 0.5)), mini(size.x - 1, floori(right - 0.5)) + 1):
				covered[y * size.x + x] = 1
				hit = true
		if not hit:
			# Too thin to reach any pixel centre: keep the pixel it sits in.
			var mid: Vector2i = Vector2i((tri[0] + tri[1] + tri[2]) / 3.0).clamp(Vector2i.ZERO, size - Vector2i.ONE)
			covered[mid.y * size.x + mid.x] = 1
	return covered


## Grows the covered pixels outward, one ring at a time, until none are left.
func _spread(pixels: PackedInt32Array, covered: PackedByteArray, size: Vector2i) -> void:
	var w: int = size.x
	var ring: PackedInt32Array = PackedInt32Array()
	for i: int in covered.size():
		if covered[i]:
			ring.append(i)
	while not ring.is_empty():
		var next: PackedInt32Array = PackedInt32Array()
		for i: int in ring:
			var x: int = i % w
			if x > 0 and not covered[i - 1]:
				covered[i - 1] = 1
				pixels[i - 1] = pixels[i]
				next.append(i - 1)
			if x < w - 1 and not covered[i + 1]:
				covered[i + 1] = 1
				pixels[i + 1] = pixels[i]
				next.append(i + 1)
			if i >= w and not covered[i - w]:
				covered[i - w] = 1
				pixels[i - w] = pixels[i]
				next.append(i - w)
			if i + w < covered.size() and not covered[i + w]:
				covered[i + w] = 1
				pixels[i + w] = pixels[i]
				next.append(i + w)
		ring = next


## The surface's UVs unrolled to three per triangle.
func _triangle_uvs(mesh: Mesh, surface: int) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var arrays: Array = mesh.surface_get_arrays(surface)
	if arrays[Mesh.ARRAY_TEX_UV] == null:
		return out
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if arrays[Mesh.ARRAY_INDEX] == null:
		return uv
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	out.resize(index.size())
	for i: int in index.size():
		out[i] = uv[index[i]]
	return out


func _mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root is MeshInstance3D and (root as MeshInstance3D).mesh:
		out.append(root as MeshInstance3D)
	for child: Node in root.get_children():
		out.append_array(_mesh_instances(child))
	return out
