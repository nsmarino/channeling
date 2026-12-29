@tool
extends RefCounted

## Blender's Local View for the 3D editor: show only the selected nodes.
##
## Nothing in the scene is changed. Each node's drawing is switched off directly
## in the RenderingServer, not through its `visible` property, so the eye icons,
## the undo history and the saved file stay as they were, and the running game is
## unaffected.
##
## Lights, probes and the environment keep working, so what you isolate stays lit.
## Not covered: GridMap, which draws without a node this can reach.

var _active: bool = false
## Instance ids of nodes whose drawing is off, and of nodes whose gizmo is off.
## Ids rather than references, as any of them can be deleted while isolated.
var _hidden: Dictionary[int, bool] = {}
var _gizmos_hidden: Dictionary[int, bool] = {}
## Drawn nodes still showing. Local View ends when the last one is removed.
var _shown: Dictionary[int, bool] = {}


func is_active() -> bool:
	return _active


func toggle(root: Node, selected: Array[Node]) -> void:
	if _active:
		exit()
	else:
		enter(root, selected)


func enter(root: Node, selected: Array[Node]) -> void:
	if root == null or _active:
		return
	var keep: Dictionary[int, bool] = _subtrees(selected)
	var all: Array[Node] = []
	_collect(root, all)

	for node: Node in all:
		if keep.has(node.get_instance_id()) and _is_drawn(node):
			_shown[node.get_instance_id()] = true
	if _shown.is_empty():
		print("[LocalView] Select something visible to isolate first.")
		return

	_active = true
	for node: Node in all:
		if not keep.has(node.get_instance_id()):
			_hide(node)


## Takes the selected nodes out of the isolated view.
func remove(selected: Array[Node]) -> void:
	if not _active:
		return
	for id: int in _subtrees(selected):
		_hide(instance_from_id(id) as Node)
		_shown.erase(id)
	for id: int in _shown.keys():
		if not is_instance_id_valid(id):
			_shown.erase(id)
	if _shown.is_empty():
		exit()


func exit() -> void:
	if not _active:
		return
	_active = false
	for id: int in _hidden:
		if not is_instance_id_valid(id):
			continue
		var node: VisualInstance3D = instance_from_id(id) as VisualInstance3D
		node.visibility_changed.disconnect(_on_node_redrawn)
		node.tree_entered.disconnect(_on_node_redrawn)
		# A node outside the tree sorts itself out when it comes back in.
		if node.is_inside_tree():
			RenderingServer.instance_set_visible(node.get_instance(), node.is_visible_in_tree())
	for id: int in _gizmos_hidden:
		if not is_instance_id_valid(id):
			continue
		var node: Node3D = instance_from_id(id) as Node3D
		if node.is_inside_tree():
			# Rebuilt rather than un-hidden, so the types switched off in the
			# viewport's Gizmos menu stay off.
			node.clear_gizmos()
			node.update_gizmos()
	_hidden.clear()
	_gizmos_hidden.clear()
	_shown.clear()


func _hide(node: Node) -> void:
	if not (node is Node3D):
		return
	var id: int = node.get_instance_id()
	if not _gizmos_hidden.has(id):
		_gizmos_hidden[id] = true
		for gizmo: Node3DGizmo in (node as Node3D).get_gizmos():
			if gizmo is EditorNode3DGizmo:
				(gizmo as EditorNode3DGizmo).set_hidden(true)
	if _is_drawn_type(node) and not _hidden.has(id):
		_hidden[id] = true
		var visual: VisualInstance3D = node as VisualInstance3D
		RenderingServer.instance_set_visible(visual.get_instance(), false)
		# Toggling an eye icon or moving a node in the tree makes it draw again.
		visual.visibility_changed.connect(_on_node_redrawn)
		visual.tree_entered.connect(_on_node_redrawn)


func _on_node_redrawn() -> void:
	_rehide.call_deferred()


func _rehide() -> void:
	if not _active:
		return
	for id: int in _hidden:
		if is_instance_id_valid(id):
			RenderingServer.instance_set_visible((instance_from_id(id) as VisualInstance3D).get_instance(), false)


## The ids of [param nodes] and everything under them.
func _subtrees(nodes: Array[Node]) -> Dictionary[int, bool]:
	var out: Dictionary[int, bool] = {}
	for node: Node in nodes:
		var under: Array[Node] = []
		_collect(node, under)
		for n: Node in under:
			out[n.get_instance_id()] = true
		# A CSG shape is drawn by the outermost combiner it belongs to.
		var csg: Node = node
		while csg is CSGShape3D and csg.get_parent() is CSGShape3D:
			csg = csg.get_parent()
		if csg != node:
			out[csg.get_instance_id()] = true
	return out


func _collect(node: Node, out: Array[Node]) -> void:
	out.append(node)
	# Internal children included: a node can draw through helpers it made itself.
	for child: Node in node.get_children(true):
		_collect(child, out)


## Nodes that put something on screen, as opposed to lighting it.
func _is_drawn_type(node: Node) -> bool:
	return node is GeometryInstance3D or node is Decal or node is FogVolume


func _is_drawn(node: Node) -> bool:
	return _is_drawn_type(node) and (node as Node3D).is_visible_in_tree()
