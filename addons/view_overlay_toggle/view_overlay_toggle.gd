@tool
extends EditorPlugin

## Blender-style "toggle viewport overlays" shortcut for the 3D editor.
##
## Godot lets you bind a shortcut to ONE built-in toggle, but not gang several
## together (or bind a key like Caps Lock at all). Each hotkey here fires its
## binding's menu items by emitting their `id_pressed` — the editor's own handler
## does the real toggle + checkmark. (There's no public API for grid/gizmo/etc.
## visibility, so driving the menus is the practical route.) Defaults:
##   - Comma (,)           → View Grid + View Gizmos
##   - Period (.)          → Lock View Rotation (tap to toggle)
##   - Slash (/)           → Local View: show only the selected nodes, tap again
##                           to show everything (local_view.gd). Also frames them
##                           in the viewport under the mouse (FRAME_LABELS)
##   - Option(Alt)+Slash   → take the selected nodes out of Local View
##   Both slash keys work, main keyboard and numpad.
##
## Setup:
##   1. Project > Project Settings > Plugins → enable "View Overlay Toggle".
##   2. REMOVE any Editor Settings shortcut bound to the same keys, or it'll
##      double-fire and cancel itself out.
##   3. Project > Tools > "Print 3D View Menu Items" dumps the exact labels your
##      build uses to the Output panel — copy the ones you want into the label
##      lists below.

## Menu-item labels each hotkey toggles together. Must match exactly — use the
## Project > Tools command below to discover them. ("View Gizmos" also hides the
## transform manipulator.)
const OVERLAY_LABELS: Array[String] = ["View Grid", "View Gizmos"]
const LOCK_LABELS: Array[String] = ["Lock View Rotation"]
## Fired in one viewport on entering Local View. "Focus Selection" (F) would only
## go to the node's origin, which can be inside a large model; this one also zooms
## to fit. Empty the list to leave the camera alone.
const FRAME_LABELS: Array[String] = ["Focus and Frame Selection"]

const LocalView: GDScript = preload("local_view.gd")

# Built in _enter_tree: [{ "shortcut": Shortcut, "labels": Array[String],
# "any_edge": bool }]. any_edge=false (normal) toggles on the press edge only. Set
# it true only for lock keys like Caps Lock, whose pressed-state mirrors the lock
# LED (there a press-only gate would fire on every other tap).
var _bindings: Array = []

var _local_view: LocalView = LocalView.new()
var _local_view_toggle: Array[Shortcut] = []
var _local_view_remove: Array[Shortcut] = []
var _in_3d_editor: bool = true


func _enter_tree() -> void:
	_bindings = [
		# Comma (,) → grid + gizmos.
		{"shortcut": _make_shortcut(KEY_COMMA, false, false, false, false), "labels": OVERLAY_LABELS, "any_edge": false},
		# Period (.) → lock view rotation. any_edge=false → fires on the press edge
		# only, so each tap flips the state and it stays (a real toggle).
		{"shortcut": _make_shortcut(KEY_PERIOD, false, false, false, false), "labels": LOCK_LABELS, "any_edge": false},
	]
	for key: Key in [KEY_SLASH, KEY_KP_DIVIDE]:
		_local_view_toggle.append(_make_shortcut(key, false, false, false, false))
		_local_view_remove.append(_make_shortcut(key, true, false, false, false))
	scene_changed.connect(_on_scene_changed)
	main_screen_changed.connect(_on_main_screen_changed)
	add_tool_menu_item("Print 3D View Menu Items", _print_menu_items)


func _exit_tree() -> void:
	_local_view.exit()
	_local_view_toggle.clear()
	_local_view_remove.clear()
	scene_changed.disconnect(_on_scene_changed)
	main_screen_changed.disconnect(_on_main_screen_changed)
	_bindings.clear()
	remove_tool_menu_item("Print 3D View Menu Items")


## Build a Shortcut from a physical key + modifiers (physical_keycode so macOS
## Option / keyboard-layout remapping doesn't break matching).
func _make_shortcut(keycode: Key, alt: bool, shift: bool, ctrl: bool, meta: bool) -> Shortcut:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.alt_pressed = alt
	ev.shift_pressed = shift
	ev.ctrl_pressed = ctrl
	ev.meta_pressed = meta
	var sc := Shortcut.new()
	sc.events = [ev]
	return sc


## Local View's keys are read here, ahead of the rest of the editor, because the
## Scene dock would otherwise take a typed "/" as a search. Text fields keep it.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or event.is_echo() or not event.is_pressed() or not _in_3d_editor:
		return
	var focus: Control = get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var selected: Array[Node] = EditorInterface.get_selection().get_selected_nodes()
	if _matches(_local_view_toggle, event):
		_local_view.toggle(EditorInterface.get_edited_scene_root(), selected)
		if _local_view.is_active():
			_frame_selection(get_viewport().get_mouse_position())
	elif _matches(_local_view_remove, event):
		if _local_view.is_active():
			_local_view.remove(selected)
			# Or their selection boxes would stay behind, outlining nothing.
			EditorInterface.get_selection().clear()
	else:
		return
	get_viewport().set_input_as_handled()


## Frames the selection in the 3D viewport under [param mouse], or in the first
## one showing when the mouse is elsewhere (the Scene dock, say). Not in all of
## them: a split layout may be holding another angle on purpose.
func _frame_selection(mouse: Vector2) -> void:
	var target: Control = null
	for i: int in 4:
		var view: Control = EditorInterface.get_editor_viewport_3d(i).get_parent() as Control
		if view == null or not view.is_visible_in_tree():
			continue
		if view.get_global_rect().has_point(mouse):
			target = view
			break
		if target == null:
			target = view
	if target == null:
		return
	# The container's parent holds that viewport's own View menu.
	for label: String in FRAME_LABELS:
		_toggle_all_matching(target.get_parent(), label)


func _matches(shortcuts: Array[Shortcut], event: InputEvent) -> bool:
	return shortcuts.any(func(sc: Shortcut) -> bool: return sc.matches_event(event))


func _on_scene_changed(_root: Node) -> void:
	_local_view.exit()


func _on_main_screen_changed(screen: String) -> void:
	_in_3d_editor = screen == "3D"


func _shortcut_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or event.is_echo():
		return
	for b: Dictionary in _bindings:
		# Normal keys fire on the press edge; any_edge keys (Caps Lock) fire on
		# either edge so every physical tap counts.
		if not bool(b["any_edge"]) and not event.is_pressed():
			continue
		var sc: Shortcut = b["shortcut"]
		if sc.matches_event(event):
			var base: Node = EditorInterface.get_base_control()
			var labels: Array[String] = b["labels"]
			for label in labels:
				_toggle_all_matching(base, label)
			get_viewport().set_input_as_handled()
			return


## Fire every PopupMenu item whose text == `label` (so a per-viewport item like
## "View Gizmos" flips in all open viewports at once). Returns how many fired.
func _toggle_all_matching(node: Node, label: String) -> int:
	var count := 0
	if node is PopupMenu:
		var pm: PopupMenu = node
		for i in pm.item_count:
			if pm.get_item_text(i) == label:
				pm.id_pressed.emit(pm.get_item_id(i))
				count += 1
	# include_internal = true: the editor builds its menus as INTERNAL children,
	# which a plain get_children() skips entirely.
	for child in node.get_children(true):
		count += _toggle_all_matching(child, label)
	return count


## Tools command: dump every non-empty editor PopupMenu and its items so you can
## copy the exact labels into the label lists above.
func _print_menu_items() -> void:
	print("--- Editor PopupMenu items (find your labels here) ---")
	_dump(EditorInterface.get_base_control())


func _dump(node: Node) -> void:
	if node is PopupMenu and (node as PopupMenu).item_count > 0:
		var pm: PopupMenu = node
		var items: Array[String] = []
		for i in pm.item_count:
			items.append(pm.get_item_text(i))
		print("%s: %s" % [pm.name, items])
	for child in node.get_children(true):
		_dump(child)
