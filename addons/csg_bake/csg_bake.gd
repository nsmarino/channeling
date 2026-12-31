@tool
extends EditorPlugin

## "Bake CSG" button in the 3D editor's toolbar. Bakes the open scene's CSG into
## `<scene>_baked.scn` beside it (see csg_baker.gd). Shift-click also unwraps a
## second set of UVs, which LightmapGI needs.
##
## Setup: Project > Project Settings > Plugins → enable "CSG Bake".

const CsgBaker: GDScript = preload("csg_baker.gd")

var _button: Button = null


func _enter_tree() -> void:
	_button = Button.new()
	_button.text = "Bake CSG"
	_button.theme_type_variation = &"FlatButton"
	_button.focus_mode = Control.FOCUS_NONE
	_button.tooltip_text = "Bake this scene's CSG into <scene>_baked.scn.\nShift-click: with lightmap UVs too (slower)."
	_button.pressed.connect(_on_pressed)
	add_control_to_container(CONTAINER_SPATIAL_EDITOR_MENU, _button)


func _exit_tree() -> void:
	remove_control_from_container(CONTAINER_SPATIAL_EDITOR_MENU, _button)
	_button.queue_free()
	_button = null


func _on_pressed() -> void:
	var lightmap_uvs: bool = Input.is_key_pressed(KEY_SHIFT)
	var root: Node = EditorInterface.get_edited_scene_root()
	if root == null:
		_toast("Bake CSG: open a scene first.", EditorToaster.SEVERITY_WARNING)
		return
	if root.scene_file_path.is_empty():
		_toast("Bake CSG: save the scene first, so the bake has somewhere to go.",
				EditorToaster.SEVERITY_WARNING)
		return
	_button.disabled = true
	# CSG rebuilds at the end of a frame, so let the last edit land.
	await get_tree().process_frame
	await get_tree().process_frame
	var path: String = CsgBaker.baked_path(root.scene_file_path)
	var result: Dictionary = CsgBaker.bake(root, path, lightmap_uvs)
	_button.disabled = false

	for warning: String in result.warnings:
		push_warning("[Bake CSG] " + warning)
	if not String(result.error).is_empty():
		_toast("Bake CSG: " + result.error, EditorToaster.SEVERITY_ERROR)
		return
	EditorInterface.get_resource_filesystem().update_file(path)
	var message: String = "Baked %d piece(s), %d triangles, to %s" % [
		result.pieces, result.triangles, path.get_file()]
	print("[Bake CSG] " + message)
	if result.warnings.is_empty():
		_toast(message, EditorToaster.SEVERITY_INFO)
	else:
		_toast(message + "\n" + "\n".join(PackedStringArray(result.warnings)),
				EditorToaster.SEVERITY_WARNING)


func _toast(message: String, severity: EditorToaster.Severity) -> void:
	EditorInterface.get_editor_toaster().push_toast(message, severity)
