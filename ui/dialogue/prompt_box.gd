extends Control

## "Talk (E)" — shown while the player stands in an Interaction's range: the prompt
## on a rounded gradient box, with the key to press as a keycap hanging off its
## lower-right corner. Styled after the Svelte prototype's `.interaction-prompt`
## (its CSS pixels × 1.5). The Interaction decides when; this only listens.
##
## A prompt written "[O] Examine" is split: "Examine" goes in the box and "O" on
## the keycap. A prompt with no "[key]" prefix shows `default_key`.

## Keycap text for prompts that don't start with "[key]". Empty = no keycap.
@export var default_key: String = "O"

@onready var panel: PanelContainer = $PanelContainer
@onready var prompt_label: Label = $PanelContainer/MarginContainer/PromptLabel
@onready var key_cap: Control = $PanelContainer/KeyAnchor/KeyCap
@onready var key_label: Label = $PanelContainer/KeyAnchor/KeyCap/KeyLabel


func _ready() -> void:
	hide()
	Events.interaction_prompt_shown.connect(_on_prompt_shown)
	Events.interaction_prompt_hidden.connect(hide)
	Events.interaction_started.connect(_on_interaction_started)


func _on_prompt_shown(text: String) -> void:
	var key: String = default_key
	var close: int = text.find("]")
	if text.begins_with("[") and close > 1:
		key = text.substr(1, close - 1)
		text = text.substr(close + 1).strip_edges()
	prompt_label.text = text
	key_label.text = key
	key_cap.visible = key != ""
	# Containers grow to fit but never shrink back by themselves.
	key_cap.reset_size()
	panel.reset_size()
	show()


func _on_interaction_started(_interaction: Node) -> void:
	hide()
