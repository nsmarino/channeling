extends Control
class_name DialogueBox

## The on-screen dialogue: a card with typewriter text in the lower part of the
## screen, the portrait to its left, and a soft vignette behind. Styled after the
## Svelte prototype's `.interaction-card` (its CSS pixels × 1.5).
##
## Three looks:
## - PERSON: dark gradient card, the speaker's name over its top edge.
## - NARRATION: light card, no name; the portrait already showing stays, dimmed.
## - Choices (`ask()`): the light card with the options listed under the question.
##
## Driven by SayStep, not by the Events bus — a step calls `say()` and awaits it,
## so a conversation is just steps running in order. The box stays open between
## consecutive SaySteps (no flicker); the Interaction calls `close()` when its
## steps are done.
##
## Advancing: the first press while text is typing reveals the whole line; the
## next press moves on.
##
## Choices: `ask()` types a question, then lists options under it. Up/down (or
## left/right) moves the highlight; only `choice_confirm_actions` picks, so the
## jump/attack presses that skip through dialogue can't choose by accident.

## Typewriter speed.
@export var characters_per_second: float = 45.0
## Any of these advances a line. `attack` is LMB, so a mouse click works too.
@export var advance_actions: Array[StringName] = [&"interact", &"jump", &"attack"]
@export var fade_in_duration: float = 0.25
@export var fade_out_duration: float = 0.25
## Seconds for one blink of the ▼ continue hint (0 = steady).
@export var hint_blink_period: float = 1.0
## How far the hint dims at the bottom of a blink.
@export_range(0.0, 1.0) var hint_min_alpha: float = 0.1

@export_group("Choices")
## Picks the highlighted option.
@export var choice_confirm_actions: Array[StringName] = [&"interact"]
@export var choice_prev_actions: Array[StringName] = [&"ui_up", &"ui_left", &"move_forward", &"move_left"]
@export var choice_next_actions: Array[StringName] = [&"ui_down", &"ui_right", &"move_back", &"move_right"]
## Options ignore input for this long after appearing, so a press meant to
## reveal the question can't also pick an answer.
@export var choice_input_delay: float = 0.2
## The highlighted option: text and the pill behind it.
@export var choice_selected_color: Color = Color(0.803922, 0.792157, 0.67451, 1)
@export var choice_selected_background: Color = Color(0.188235, 0.117647, 0.011765, 1)
@export var choice_unselected_color: Color = Color(0.196078, 0.196078, 0.196078, 0.75)

@export_group("Look")
## The keycap on the card's lower-right corner (empty = none).
@export var continue_key_text: String = "O"
@export var person_text_color: Color = Color(0.803922, 0.792157, 0.67451, 1)
@export var person_hint_color: Color = Color(1, 1, 1, 1)
@export var narration_text_color: Color = Color(0.196078, 0.196078, 0.196078, 0.9)
@export var narration_hint_color: Color = Color(0.196078, 0.196078, 0.196078, 1)
## The portrait's opacity while the narrator talks over it.
@export_range(0.0, 1.0) var narration_portrait_alpha: float = 0.6
## Seconds to cross-fade between the person and narration looks.
@export var state_fade_duration: float = 0.2

signal _line_advanced
signal _choice_made(index: int)

@onready var vignette: ColorRect = $Vignette
@onready var layout: HBoxContainer = $Layout
@onready var portrait_rect: TextureRect = $Layout/Portrait
@onready var person_background: CanvasItem = $Layout/Card/PersonBackground/Gradient
@onready var narration_background: CanvasItem = $Layout/Card/NarrationBackground
@onready var body_label: RichTextLabel = $Layout/Card/MarginContainer/VBoxContainer/BodyText
@onready var choices_box: VBoxContainer = $Layout/Card/MarginContainer/VBoxContainer/Choices
@onready var speaker_label: Label = $Layout/Card/Overlay/SpeakerLabel
@onready var key_cap: Control = $Layout/Card/Overlay/KeyCap
@onready var key_label: Label = $Layout/Card/Overlay/KeyCap/KeyLabel
@onready var continue_hint: Label = $Layout/Card/Overlay/ContinueHint

var _current_text: String = ""
var _reveal_progress: float = 0.0
var _is_typing: bool = false
var _waiting_for_advance: bool = false
var _is_transitioning: bool = false
var _hint_time: float = 0.0
# Options of the question being asked (empty when not asking).
var _options: Array[String] = []
var _choice: int = 0
# The options are listed and taking input (after choice_input_delay).
var _choosing: bool = false
# The portrait of this conversation, which narration without one of its own keeps.
var _portrait: Texture2D
var _look_tween: Tween


func _ready() -> void:
	add_to_group("dialogue_box")
	hide()
	_set_vignette(0.0)
	key_label.text = continue_key_text
	key_cap.visible = not continue_key_text.is_empty()


## Show `lines` one at a time under `speaker`, waiting for the player to advance
## each. Returns once the last line is dismissed; the box stays open.
## With `narration`, the narrator is talking: `speaker` is ignored, and the
## portrait already showing stays (dimmed) unless `portrait` replaces it.
func say(speaker: String, portrait: Texture2D, lines: Array[String], narration: bool = false) -> void:
	if lines.is_empty():
		return
	if portrait != null or not narration:
		_portrait = portrait
	if narration:
		await _open_for("", _portrait, true, narration_portrait_alpha)
	else:
		await _open_for(speaker, _portrait, false, 1.0)
	for line: String in lines:
		_show_line(line)
		await _line_advanced


## Type `question`, then list `options` under it and wait for the player to pick
## one. Returns the chosen index (the first option starts highlighted). The box
## stays open afterwards, like say().
func ask(speaker: String, portrait: Texture2D, question: String, options: Array[String]) -> int:
	if options.is_empty():
		return -1
	# The narration look, but with the portrait (the item on offer) at full strength.
	await _open_for(speaker, portrait, true, 1.0)
	_options = options
	_choice = 0
	# Lay the options out (invisible) before typing, so the question doesn't jump
	# up when they appear.
	_build_choices()
	_show_line(question)
	var index: int = await _choice_made
	_options = []
	_choosing = false
	_clear_choices()
	return index


# Load this speaker before the intro, so a reopened box doesn't fade in still
# showing the previous run's speaker and line.
func _open_for(speaker: String, portrait: Texture2D, light: bool, portrait_alpha: float) -> void:
	speaker_label.text = speaker
	speaker_label.visible = not speaker.is_empty()
	portrait_rect.texture = portrait
	portrait_rect.visible = portrait != null
	_apply_look(light, portrait_alpha)
	if not visible:
		body_label.text = ""
		continue_hint.visible = false
		_clear_choices()
		show()
		await _play_intro_transition()


## Fade the box out. Safe to call when it's already hidden.
func close() -> void:
	if not visible:
		return
	_is_typing = false
	_waiting_for_advance = false
	_choosing = false
	continue_hint.visible = false
	await _play_outro_transition()
	_clear_choices()
	hide()
	_current_text = ""
	portrait_rect.texture = null
	_portrait = null


# Switch between the dark (person) and light (narration, choices) card. Cross-fades
# when the box is already open; a box about to fade in starts in the right look.
func _apply_look(light: bool, portrait_alpha: float) -> void:
	body_label.add_theme_color_override(&"default_color",
			narration_text_color if light else person_text_color)
	continue_hint.add_theme_color_override(&"font_color",
			narration_hint_color if light else person_hint_color)
	if _look_tween:
		_look_tween.kill()
	var duration: float = state_fade_duration if visible else 0.0
	_look_tween = create_tween().set_parallel(true)
	_look_tween.tween_property(person_background, ^"modulate:a", 0.0 if light else 1.0, duration)
	_look_tween.tween_property(narration_background, ^"modulate:a", 1.0 if light else 0.0, duration)
	_look_tween.tween_property(portrait_rect, ^"modulate:a", portrait_alpha, duration)


func is_open() -> bool:
	return visible


func _process(delta: float) -> void:
	if not visible:
		return
	if continue_hint.visible:
		_blink_hint(delta)
	if not _is_typing:
		return
	_reveal_progress += characters_per_second * delta
	var visible_chars: int = mini(_current_text.length(), int(floor(_reveal_progress)))
	body_label.visible_characters = visible_chars
	if visible_chars >= _current_text.length():
		_finish_typing()


func _unhandled_input(event: InputEvent) -> void:
	if not visible or _is_transitioning:
		return
	if _choosing:
		_handle_choice_input(event)
		return
	if not _is_advance(event):
		return
	get_viewport().set_input_as_handled()
	if _is_typing:
		body_label.visible_characters = _current_text.length()
		_finish_typing()
	elif _waiting_for_advance:
		_waiting_for_advance = false
		continue_hint.visible = false
		_line_advanced.emit()


func _is_advance(event: InputEvent) -> bool:
	return _pressed_any(event, advance_actions)


func _pressed_any(event: InputEvent, actions: Array[StringName]) -> bool:
	if event.is_echo():
		return false
	for action: StringName in actions:
		if InputMap.has_action(action) and event.is_action_pressed(action):
			return true
	return false


func _handle_choice_input(event: InputEvent) -> void:
	if _pressed_any(event, choice_confirm_actions):
		get_viewport().set_input_as_handled()
		_choosing = false
		_choice_made.emit(_choice)
	elif _pressed_any(event, choice_prev_actions):
		get_viewport().set_input_as_handled()
		_set_choice(wrapi(_choice - 1, 0, _options.size()))
	elif _pressed_any(event, choice_next_actions):
		get_viewport().set_input_as_handled()
		_set_choice(wrapi(_choice + 1, 0, _options.size()))


# Lay the options out under the question, invisible until it has typed out.
func _build_choices() -> void:
	_clear_choices()
	var font: Font = body_label.get_theme_font(&"normal_font")
	var font_size: int = body_label.get_theme_font_size(&"normal_font_size")
	for option: String in _options:
		var label := Label.new()
		label.text = option
		label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		label.add_theme_font_override(&"font", font)
		label.add_theme_font_size_override(&"font_size", font_size)
		choices_box.add_child(label)
	choices_box.modulate.a = 0.0
	choices_box.visible = true
	_set_choice(_choice)


# The question has finished typing: show the options, then take input shortly after.
func _reveal_choices() -> void:
	var tween := create_tween()
	tween.tween_property(choices_box, ^"modulate:a", 1.0, 0.15)
	if choice_input_delay > 0.0:
		await get_tree().create_timer(choice_input_delay).timeout
	if not _options.is_empty() and visible:
		_choosing = true


func _set_choice(index: int) -> void:
	_choice = index
	for i: int in choices_box.get_child_count():
		var label := choices_box.get_child(i) as Label
		var selected: bool = i == index
		# Every option has the pill, see-through unless selected, so the text never
		# moves as the highlight does.
		var pill := StyleBoxFlat.new()
		pill.bg_color = choice_selected_background if selected else Color.TRANSPARENT
		pill.set_corner_radius_all(6)
		pill.content_margin_left = 14.0
		pill.content_margin_right = 14.0
		pill.content_margin_top = 3.0
		pill.content_margin_bottom = 3.0
		label.add_theme_stylebox_override(&"normal", pill)
		label.add_theme_color_override(&"font_color",
				choice_selected_color if selected else choice_unselected_color)


func _clear_choices() -> void:
	for child: Node in choices_box.get_children():
		choices_box.remove_child(child)
		child.queue_free()
	choices_box.visible = false


func _show_line(text: String) -> void:
	_current_text = text
	body_label.text = text
	body_label.visible_characters = 0
	continue_hint.visible = false
	_reveal_progress = 0.0
	_waiting_for_advance = false
	_is_typing = true


func _finish_typing() -> void:
	_is_typing = false
	if not _options.is_empty():
		_reveal_choices()  # a question: show the options instead of the ▼ hint
		return
	_waiting_for_advance = true
	_hint_time = 0.0  # each line's hint starts fully lit
	continue_hint.modulate.a = 1.0
	continue_hint.visible = true


# Fade the ▼ hint in and out: lit for the first half of each period, dim for
# the second, with soft edges.
func _blink_hint(delta: float) -> void:
	_hint_time += delta
	if hint_blink_period <= 0.0:
		continue_hint.modulate.a = 1.0
		return
	var wave: float = 0.5 + 0.5 * cos(TAU * _hint_time / hint_blink_period)
	continue_hint.modulate.a = lerpf(hint_min_alpha, 1.0, smoothstep(0.2, 0.8, wave))


func _play_intro_transition() -> void:
	_is_transitioning = true
	layout.modulate.a = 0.0
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(layout, ^"modulate:a", 1.0, fade_in_duration)
	tween.tween_method(_set_vignette, _vignette_amount(), 1.0, fade_in_duration)
	await tween.finished
	_is_transitioning = false


func _play_outro_transition() -> void:
	_is_transitioning = true
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_property(layout, ^"modulate:a", 0.0, fade_out_duration)
	tween.tween_method(_set_vignette, _vignette_amount(), 0.0, fade_out_duration)
	await tween.finished
	_is_transitioning = false


func _set_vignette(amount: float) -> void:
	var mat := vignette.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter(&"amount", amount)


func _vignette_amount() -> float:
	var mat := vignette.material as ShaderMaterial
	return float(mat.get_shader_parameter(&"amount")) if mat else 0.0
