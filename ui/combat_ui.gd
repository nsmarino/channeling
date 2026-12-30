extends CanvasLayer

## Minimal HUD: a fixed center crosshair and three resource rows polled from the
## player (power pips, the energy bar, health pips).
##
## Everything is POLLED rather than signal-driven. The player owns its own numbers
## and broadcasts nothing about them, so the HUD stays a pure reader — it can be
## removed, duplicated or rebuilt without the player knowing it exists.

@export_group("Resource Pips")
## How many power pips to draw. Keep equal to the player's `max_power` — any pip
## past it can never fill and just reads as broken.
@export var power_pips: int = 10
## How many health pips to draw. Should match the player's `max_hp`.
@export var health_pips: int = 6
## Size of a single pip. Width > height gives the ellipse its squash.
@export var pip_size: Vector2 = Vector2(20.0, 14.0)
@export var pip_spacing: int = 5
@export var power_color: Color = Color(1.0, 0.82, 0.25)
@export var health_color: Color = Color(1.0, 0.30, 0.36)
## Opacity of an empty pip. Drawn at reduced alpha rather than hidden, so the row
## always shows the CAPACITY as well as the amount — you can see what you're
## working toward, which is the whole reason it's pips and not a number.
@export_range(0.0, 1.0, 0.05) var empty_alpha: float = 0.5
@export_range(0.0, 1.0, 0.05) var filled_alpha: float = 1.0

@export_group("Health Pips")
## Health pips are images: one per point of max HP, showing `health_full_texture`
## while that point is held and `health_empty_texture` once it's lost. Leave
## either empty to fall back to the coloured ellipses above.
@export var health_full_texture: Texture2D = preload("res://ui/hud/health_pip_full.png")
@export var health_empty_texture: Texture2D = preload("res://ui/hud/health_pip_empty.png")
## On-screen size of one health pip. The PNGs are 108 px, so 36 stays crisp.
@export var health_pip_size: Vector2 = Vector2(36.0, 36.0)

@export_group("Health Damage")
## Seconds for the white flash on every health pip to fade after the player is
## hit. 0 = no flash. Image pips only, like the scale-down below.
@export_range(0.0, 1.0, 0.01) var hurt_flash_time: float = 0.18
## Scale a lost health pip settles at.
@export_range(0.1, 1.0, 0.05) var empty_pip_scale: float = 0.8
## Seconds for a lost pip to shrink to `empty_pip_scale` (and for a healed one
## to grow back). The scale overshoots slightly before settling.
@export_range(0.01, 1.0, 0.01) var pip_scale_time: float = 0.25

@export_group("Power Pips")
## Power pips as images, like the health pips: `power_full_texture` per point
## held, `power_empty_texture` for the rest. Leave either empty to fall back to
## the coloured ellipses above.
@export var power_full_texture: Texture2D = preload("res://ui/hud/power_pip_full.png")
@export var power_empty_texture: Texture2D = preload("res://ui/hud/health_pip_empty.png")
## On-screen size of one power pip.
@export var power_pip_size: Vector2 = Vector2(20.0, 20.0)

@export_group("Ability Slots")
## Lower-right list of the slotted abilities: "1: Power Slam  4 ●", one row per
## slot. Polled like everything else here, so equipping or swapping shows up on
## its own.
@export var show_ability_slots: bool = true
## The player's AbilitySlots, relative to the player.
@export var ability_slots_path: NodePath = ^"AbilitySlots"
## How a slot's key is written before its name; %s is the key, read from the
## slot's input action (its first keyboard binding). Matches the "[U] Items" hint.
@export var slot_key_format: String = "[%s]"
## Optional per-slot override for the key text (index = slot). Empty entries, or
## a slot past the end, use the input map.
@export var slot_key_labels: Array[String] = []
## Shown in place of the name for an empty slot.
@export var empty_slot_text: String = "—"
## Font, colour and shadow match the dialogue box's speaker name.
@export var ability_font: Font = preload("res://assets/fonts/InriaSerif-Italic.ttf")
@export_range(8, 64, 1) var ability_font_size: int = 22
@export var ability_font_color: Color = Color(1, 1, 1, 1)
@export_range(0, 16, 1) var ability_shadow_size: int = 3
@export var ability_shadow_color: Color = Color(0.188235, 0.117647, 0.011765, 0.8)
@export var ability_shadow_offset: Vector2 = Vector2(2.0, 2.0)
## On-screen size of the power pip beside the cost (uses `power_full_texture`).
@export var ability_cost_pip_size: Vector2 = Vector2(20.0, 20.0)
## Gap between the screen's lower-right corner and the list.
@export_range(0, 200, 1) var ability_margin: int = 24
@export_range(0, 40, 1) var ability_row_spacing: int = 4
## Opacity of a row whose cost can't be paid right now (0 power, say). 1 = no dimming.
@export_range(0.0, 1.0, 0.05) var unaffordable_alpha: float = 0.45
## Side-to-side shake of a row when its ability is pressed without enough power
## (the heal hint too). Pixels at the first swing; each swing is smaller.
@export_range(0.0, 40.0, 0.5) var refuse_shake_distance: float = 8.0
## Seconds the whole shake takes.
@export_range(0.05, 1.0, 0.01) var refuse_shake_time: float = 0.3

@export_group("Heal Hint")
## A line under the health pips for the player's fixed heal ability —
## "[P] Heal 10 ●" — read from the ability itself (its key, name and power cost),
## styled like the ability slots and dimmed the same way when unaffordable.
@export var show_heal_hint: bool = true
## The heal ability, relative to the player.
@export var heal_ability_path: NodePath = ^"HealAbility"

@onready var crosshair: Control = $Crosshair
@onready var energy_bar: Range = $Resources/Energy
@onready var power_row: HBoxContainer = $Resources/PowerRow
@onready var health_row: HBoxContainer = $Resources/HealthRow

var _player: Node = null
var _power_pool: Array[Panel] = []
var _health_pool: Array[Panel] = []
var _power_icons: Array[TextureRect] = []
var _health_icons: Array[TextureRect] = []
# White twin over each health icon, faded in and out for the hurt flash.
var _health_flashes: Array[TextureRect] = []
var _health_tweens: Array[Tween] = []
var _flash_tween: Tween
var _shown_hp: int = -1
var _hit_source: Node = null

var _ability_box: VBoxContainer = null
var _ability_label_settings: LabelSettings = null
# One entry per slot row: {row, name, cost, pip}.
var _ability_rows: Array[Dictionary] = []
var _heal_row: Dictionary = {}
# Abilities whose `insufficient_power` the HUD already listens to.
var _watched_abilities: Array[PlayerAbility] = []


func _ready() -> void:
	add_to_group(&"hud_layer")  # Cinematic.hide_hud() hides these
	_player = get_tree().get_first_node_in_group("player")
	crosshair.visible = true
	power_row.add_theme_constant_override(&"separation", pip_spacing)
	health_row.add_theme_constant_override(&"separation", pip_spacing)
	if _has_textures(power_full_texture, power_empty_texture):
		_build_icons(power_row, _power_icons, power_pips, power_pip_size, power_empty_texture)
	else:
		_build_pips(power_row, _power_pool, power_pips, power_color)
	if _has_textures(health_full_texture, health_empty_texture):
		_build_icons(health_row, _health_icons, health_pips, health_pip_size, health_empty_texture)
		_build_health_flashes()
	else:
		_build_pips(health_row, _health_pool, health_pips, health_color)


## An "ellipse" is a Panel with a StyleBoxFlat whose corner radius exceeds half its
## height, which rounds it fully — no texture asset, and it stays crisp at any
## size. Colour lives in the stylebox; FILL is expressed through `modulate.a`, so
## updating a row every frame is one float per pip and no styleboxes are rebuilt.
func _build_pips(row: HBoxContainer, pool: Array[Panel], count: int, color: Color) -> void:
	for child in row.get_children():
		child.queue_free()
	pool.clear()

	var style := StyleBoxFlat.new()
	style.bg_color = color
	var r: int = int(maxf(pip_size.x, pip_size.y))
	style.corner_radius_top_left = r
	style.corner_radius_top_right = r
	style.corner_radius_bottom_right = r
	style.corner_radius_bottom_left = r

	for i in count:
		var pip := Panel.new()
		pip.custom_minimum_size = pip_size
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Shared, never mutated — every pip points at the same resource.
		pip.add_theme_stylebox_override(&"panel", style)
		pip.modulate.a = empty_alpha
		row.add_child(pip)
		pool.append(pip)


func _has_textures(full: Texture2D, empty: Texture2D) -> bool:
	return full != null and empty != null


## Image pips: a TextureRect each, scaled to `size`; filling swaps the texture.
func _build_icons(row: HBoxContainer, pool: Array[TextureRect], count: int, size: Vector2, empty: Texture2D) -> void:
	for child in row.get_children():
		child.queue_free()
	pool.clear()
	for i in count:
		var icon := TextureRect.new()
		icon.custom_minimum_size = size
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = empty
		row.add_child(icon)
		pool.append(icon)


## Each health icon gets a white silhouette child filling it (so it scales with
## the icon) and a pivot at its centre, so scale tweens grow and shrink in place.
func _build_health_flashes() -> void:
	_health_flashes.clear()
	_health_tweens.clear()
	for icon in _health_icons:
		icon.pivot_offset = health_pip_size * 0.5
		# The row may size the icon differently from its minimum; keep the pivot central.
		icon.resized.connect(func() -> void: icon.pivot_offset = icon.size * 0.5)
		var flash := TextureRect.new()
		flash.set_anchors_preset(Control.PRESET_FULL_RECT)
		flash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flash.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flash.modulate.a = 0.0
		icon.add_child(flash)
		_health_flashes.append(flash)
		_health_tweens.append(null)


func _fill_icons(pool: Array[TextureRect], filled: int, full: Texture2D, empty: Texture2D) -> void:
	for i in pool.size():
		pool[i].texture = full if i < filled else empty


func _fill_pips(pool: Array[Panel], filled: int) -> void:
	for i in pool.size():
		pool[i].modulate.a = filled_alpha if i < filled else empty_alpha


func _process(_delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	_update_health()
	_update_power()
	_update_energy()
	_update_ability_slots()
	_update_heal_hint()


func _update_health() -> void:
	if is_instance_valid(_player) and "hp" in _player:
		var hp: int = int(_player.hp)
		_fill_icons(_health_icons, hp, health_full_texture, health_empty_texture)
		_fill_pips(_health_pool, hp)
		_connect_hit()
		_update_health_scales(hp)


## Listen for the player's `hit` (the hurt flash). Re-run each frame since the
## player can be found late or replaced.
func _connect_hit() -> void:
	if _hit_source == _player or not _player.has_signal("hit"):
		return
	_hit_source = _player
	_player.connect("hit", _on_player_hit)


## Pips that just emptied shrink; pips that just refilled (a heal) grow back.
## The first reading only sets the scales, so loading in hurt doesn't animate.
func _update_health_scales(hp: int) -> void:
	if _health_icons.is_empty() or hp == _shown_hp:
		return
	var first: bool = _shown_hp < 0
	_shown_hp = hp
	for i in _health_icons.size():
		var target: float = 1.0 if i < hp else empty_pip_scale
		var icon: TextureRect = _health_icons[i]
		if is_equal_approx(icon.scale.x, target):
			continue
		if _health_tweens[i]:
			_health_tweens[i].kill()
		if first:
			icon.scale = Vector2.ONE * target
			continue
		var tween: Tween = create_tween()
		tween.tween_property(icon, "scale", Vector2.ONE * target, pip_scale_time) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_health_tweens[i] = tween


## Flash every health pip white, fading out over `hurt_flash_time`.
func _on_player_hit(_amount: int) -> void:
	if _health_flashes.is_empty() or hurt_flash_time <= 0.0:
		return
	if _flash_tween:
		_flash_tween.kill()
	_flash_tween = create_tween().set_parallel(true)
	# The HUD redraws in _process, so read hp now rather than the icons' textures.
	var hp: int = int(_player.hp) if is_instance_valid(_player) and "hp" in _player else 0
	for i in _health_flashes.size():
		var flash: TextureRect = _health_flashes[i]
		flash.texture = Silhouette.of(health_full_texture if i < hp else health_empty_texture)
		flash.modulate.a = 1.0
		_flash_tween.tween_property(flash, "modulate:a", 0.0, hurt_flash_time)


func _update_power() -> void:
	if is_instance_valid(_player) and "power" in _player:
		_fill_icons(_power_icons, int(_player.power), power_full_texture, power_empty_texture)
		_fill_pips(_power_pool, int(_player.power))


func _update_energy() -> void:
	if is_instance_valid(_player) and "energy" in _player and "max_energy" in _player:
		energy_bar.max_value = _player.max_energy
		energy_bar.value = _player.energy


# --- Ability slots ------------------------------------------------------------

func _get_ability_slots() -> AbilitySlots:
	if not is_instance_valid(_player) or ability_slots_path == NodePath():
		return null
	return _player.get_node_or_null(ability_slots_path) as AbilitySlots


func _update_ability_slots() -> void:
	var slots: AbilitySlots = _get_ability_slots() if show_ability_slots else null
	if slots == null:
		if _ability_box:
			_ability_box.visible = false
		return
	if _ability_box == null:
		_build_ability_box()
	_ability_box.visible = true
	while _ability_rows.size() < slots.get_slot_count():
		_add_ability_row()
	for i in _ability_rows.size():
		var entry: Dictionary = _ability_rows[i]
		var row: Control = entry.row
		row.visible = i < slots.get_slot_count()
		if not row.visible:
			continue
		_fill_ability_row(entry, _slot_key_text(slots, i), slots.get_equipped(i))


## One row's text, cost and dimming: "<key> <name>  <cost> ●", the cost hidden
## when it's 0, an empty slot shown as `empty_slot_text`.
func _fill_ability_row(entry: Dictionary, key_text: String, ability: PlayerAbility) -> void:
	entry["ability"] = ability
	_watch_ability(ability)
	var row: Control = entry.row
	var label: Label = entry.name
	var cost: Label = entry.cost
	var pip: TextureRect = entry.pip
	var title: String = ability.get_display_name() if ability else empty_slot_text
	label.text = "%s %s" % [key_text, title] if key_text != "" else title
	var power_cost: int = ability.power_cost if ability else 0
	cost.visible = power_cost > 0
	pip.visible = power_cost > 0 and power_full_texture != null
	cost.text = str(power_cost)
	row.modulate.a = 1.0 if ability == null or ability.can_afford() else unaffordable_alpha


## Shared by the slot rows and the heal hint, built on first use.
func _get_ability_label_settings() -> LabelSettings:
	if _ability_label_settings == null:
		_ability_label_settings = LabelSettings.new()
		_ability_label_settings.font = ability_font
		_ability_label_settings.font_size = ability_font_size
		_ability_label_settings.font_color = ability_font_color
		_ability_label_settings.shadow_size = ability_shadow_size
		_ability_label_settings.shadow_color = ability_shadow_color
		_ability_label_settings.shadow_offset = ability_shadow_offset
	return _ability_label_settings


func _build_ability_box() -> void:
	_ability_box = VBoxContainer.new()
	_ability_box.name = "AbilitySlots"
	_ability_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ability_box.alignment = BoxContainer.ALIGNMENT_END
	_ability_box.add_theme_constant_override(&"separation", ability_row_spacing)
	add_child(_ability_box)
	# Pinned to the lower-right corner and growing up and to the left, so longer
	# names or extra slots never push it off screen.
	_ability_box.set_anchors_and_offsets_preset(
		Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, ability_margin)
	_ability_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_ability_box.grow_vertical = Control.GROW_DIRECTION_BEGIN


func _add_ability_row() -> void:
	var entry: Dictionary = _make_ability_row()
	var row: HBoxContainer = entry.row
	row.alignment = BoxContainer.ALIGNMENT_END
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	_ability_box.add_child(row)
	_ability_rows.append(entry)


## An unparented "<label> <cost> <pip>" row; the caller places and aligns it.
func _make_ability_row() -> Dictionary:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 6)

	var label := Label.new()
	label.label_settings = _get_ability_label_settings()
	row.add_child(label)

	# A little gap between the name and its cost.
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(6.0, 0.0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(gap)

	var cost := Label.new()
	cost.label_settings = _get_ability_label_settings()
	row.add_child(cost)

	var pip := TextureRect.new()
	pip.texture = power_full_texture
	pip.custom_minimum_size = ability_cost_pip_size
	pip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pip)
	return {"row": row, "name": label, "cost": cost, "pip": pip}


# --- Heal hint ------------------------------------------------------------------

## Under the health pips, so it sits with the thing it refills.
func _update_heal_hint() -> void:
	var heal: PlayerAbility = null
	if show_heal_hint and is_instance_valid(_player) and heal_ability_path != NodePath():
		heal = _player.get_node_or_null(heal_ability_path) as PlayerAbility
	if heal == null or not heal.unlocked:
		if not _heal_row.is_empty():
			(_heal_row.row as Control).visible = false
		return
	if _heal_row.is_empty():
		_heal_row = _make_ability_row()
		health_row.get_parent().add_child(_heal_row.row)
	(_heal_row.row as Control).visible = true
	var key: String = _action_key_text(heal.input_action)
	if key != "" and "%s" in slot_key_format:
		key = slot_key_format % key
	_fill_ability_row(_heal_row, key, heal)


## "[[]" for a slot bound to `[`: the override if set, else the slot action's
## first keyboard key, else the slot number.
func _slot_key_text(slots: AbilitySlots, slot: int) -> String:
	var key: String = ""
	if slot < slot_key_labels.size():
		key = slot_key_labels[slot]
	if key == "" and slot < slots.slot_actions.size():
		key = _action_key_text(slots.slot_actions[slot])
	if key == "":
		key = str(slot + 1)
	return slot_key_format % key if "%s" in slot_key_format else key


## The printable character of an action's first keyboard binding ("U", "[", "'"),
## falling back to Godot's key name ("Space") for keys that don't print.
func _action_key_text(action: StringName) -> String:
	if action == &"" or not InputMap.has_action(action):
		return ""
	for event in InputMap.action_get_events(action):
		var key := event as InputEventKey
		if key == null:
			continue
		if key.unicode > 32:
			return String.chr(key.unicode).to_upper()
		var code: Key = key.keycode
		if code == KEY_NONE:
			code = DisplayServer.keyboard_get_keycode_from_physical(key.physical_keycode)
		return OS.get_keycode_string(code)
	return ""


# --- Refusal shake ----------------------------------------------------------------

func _watch_ability(ability: PlayerAbility) -> void:
	if ability == null or ability in _watched_abilities:
		return
	_watched_abilities.append(ability)
	ability.insufficient_power.connect(_on_insufficient_power.bind(ability))


## Shake every row currently showing `ability` (a slot and the heal hint alike).
func _on_insufficient_power(ability: PlayerAbility) -> void:
	for entry in _ability_rows:
		if entry.get("ability") == ability:
			_shake_row(entry)
	if not _heal_row.is_empty() and _heal_row.get("ability") == ability:
		_shake_row(_heal_row)


## A quick decaying side-to-side wobble. The row sits in a container, which only
## re-lays it out when its contents change size, so a short offset tween holds;
## the row is put back and its container re-sorted when the shake ends.
func _shake_row(entry: Dictionary) -> void:
	var row: Control = entry.row
	if refuse_shake_distance <= 0.0 or not row.visible:
		return
	var old: Tween = entry.get("shake") as Tween
	var base_x: float = float(entry.get("shake_base_x", row.position.x))
	if old and old.is_valid():
		old.kill()
	else:
		base_x = row.position.x
	entry["shake_base_x"] = base_x
	var swings: Array[float] = [1.0, -1.0, 0.6, -0.6, 0.3, 0.0]
	var step: float = refuse_shake_time / swings.size()
	var tween: Tween = create_tween()
	for swing in swings:
		tween.tween_property(row, "position:x", base_x + swing * refuse_shake_distance, step) \
				.set_trans(Tween.TRANS_SINE)
	tween.finished.connect(func() -> void:
		row.position.x = base_x
		var parent := row.get_parent() as Container
		if parent:
			parent.queue_sort())
	entry["shake"] = tween
