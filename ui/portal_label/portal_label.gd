extends Control

## Where a portal leads ("To Lower Gatehouse"), shown while the player stands in
## front of one. The PromptBox's look without the keycap: portals fire on walking in,
## so there is nothing to press.
##
## Each Portal holds its own `label_text` and decides when the player is in front of
## it; this shows the nearest. Looked up every physics frame rather than signalled,
## so a portal freed mid-trip can't leave its label behind.

@export_range(0.0, 1.0, 0.01) var fade_duration: float = 0.15

var _shown: bool = false
var _tween: Tween

@onready var panel: PanelContainer = $PanelContainer
@onready var label: Label = $PanelContainer/MarginContainer/Label
## These share this spot on screen, so they win when both want it.
@onready var prompt_box: Control = get_node_or_null(^"../PromptBox") as Control
@onready var key_items_ui: KeyItemsUI = get_node_or_null(^"../../KeyItemsUI") as KeyItemsUI


func _ready() -> void:
	modulate.a = 0.0


func _physics_process(_delta: float) -> void:
	var portal: Portal = _find_portal()
	if portal and label.text != portal.label_text:
		label.text = portal.label_text
		panel.reset_size()  # containers grow to fit but don't shrink by themselves
	_set_shown(portal != null)


func _find_portal() -> Portal:
	if prompt_box and prompt_box.visible:
		return null
	if key_items_ui and key_items_ui.is_inspecting():
		return null
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	if player == null:
		return null
	# In a conversation or cutscene, or already travelling.
	if not bool(player.call("is_control_enabled")) or bool(player.call("is_scripted_move_claimed")):
		return null
	var nearest: Portal = null
	var nearest_distance: float = INF
	for node: Node in get_tree().get_nodes_in_group(&"portal"):
		var portal := node as Portal
		if portal == null or portal.label_text.is_empty() or not portal.is_in_front(player):
			continue
		var distance: float = portal.global_position.distance_to(player.global_position)
		if distance < nearest_distance:
			nearest = portal
			nearest_distance = distance
	return nearest


func _set_shown(value: bool) -> void:
	if value == _shown:
		return
	_shown = value
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, ^"modulate:a", 1.0 if value else 0.0, fade_duration)
