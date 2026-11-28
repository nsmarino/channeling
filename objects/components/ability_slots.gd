extends Component
class_name AbilitySlots

## The player's swappable ability slots: maps the slot buttons (`ability_1`,
## `ability_2`, …) to whichever PlayerAbility is equipped in each.
##
## FIXED vs SLOTTED. A fixed ability (Dash) lives directly on the player and reads
## its own `input_action`. A slotted ability lives as a CHILD OF THIS NODE, leaves
## `input_action` empty, and is fired from here. Moving an ability between the two
## is just moving its node.
##
## OWNED vs EQUIPPED. Every PlayerAbility child is one the player owns. Equipping
## only changes which slot points at it — owned abilities are never freed, so an
## ability unequipped mid-cast simply finishes (it keeps ticking; only its input
## stops), and cooldowns keep running while it sits in the bag. That is the whole
## reason for keeping them alive rather than instancing on equip: freeing an
## ability that holds the body claim would leave the player frozen.
##
## Phase 1: the loadout is `starting_loadout`, set in the Inspector. Later the
## owned set and the loadout move to a session autoload (the player node is rebuilt
## on every restart), and this node builds itself from that on load.

## Emitted whenever a slot's contents change (`ability` null = emptied). For a
## HUD slot icon.
signal loadout_changed(slot: int, ability: PlayerAbility)

## One input action per slot, in slot order. Add an entry for a third slot.
@export var slot_actions: Array[StringName] = [&"ability_1", &"ability_2"]
## What each slot starts with: a path (relative to this node) to an owned ability
## child, one entry per slot. Empty entry = empty slot.
@export var starting_loadout: Array[NodePath] = []

@export var debug_log: bool = false

var _equipped: Array[PlayerAbility] = []


func _setup() -> void:
	_equipped.resize(slot_actions.size())
	for ability in get_owned():
		if ability.input_action != &"":
			# A slotted ability that also reads its own button would fire twice
			# (or from a button it isn't slotted to). The slot owns the input.
			push_warning("[AbilitySlots] %s has input_action '%s' — cleared; slotted abilities are fired by their slot."
				% [String(ability.name), String(ability.input_action)])
			ability.input_action = &""
	for i in mini(starting_loadout.size(), slot_actions.size()):
		if starting_loadout[i] == NodePath():
			continue
		var ability := get_node_or_null(starting_loadout[i]) as PlayerAbility
		if ability == null:
			push_warning("[AbilitySlots] starting_loadout[%d] '%s' is not a PlayerAbility child."
				% [i, String(starting_loadout[i])])
			continue
		equip(i, ability)
	set_physics_process(true)


func _physics_process(_delta: float) -> void:
	if not _host_accepts_input():
		return
	for i in slot_actions.size():
		var action: StringName = slot_actions[i]
		if action != &"" and Input.is_action_just_pressed(action):
			try_activate_slot(i)


## False while a cutscene or interaction holds the player. try_activate() doesn't
## check this itself (only an ability's own input polling does), so the slot must.
func _host_accepts_input() -> bool:
	return host == null or not host.has_method("is_control_enabled") \
		or bool(host.call("is_control_enabled"))


## Fire whatever is in `slot`. Returns whether it activated. Also the entry point
## for tests and anything triggering a slot from outside.
func try_activate_slot(slot: int) -> bool:
	var ability := get_equipped(slot)
	if ability == null:
		return false
	var fired: bool = ability.try_activate()
	if debug_log:
		print("[AbilitySlots] Slot %d (%s): %s" % [
			slot + 1, String(ability.name), "fired" if fired else "refused"])
	return fired


func get_slot_count() -> int:
	return slot_actions.size()


## The ability in `slot`, or null when empty or out of range.
func get_equipped(slot: int) -> PlayerAbility:
	if slot < 0 or slot >= _equipped.size():
		return null
	return _equipped[slot]


## Slot index holding `ability`, or -1.
func get_slot_of(ability: PlayerAbility) -> int:
	return _equipped.find(ability)


## Every ability the player owns (equipped or not) — the PlayerAbility children.
func get_owned() -> Array[PlayerAbility]:
	var owned: Array[PlayerAbility] = []
	for child in get_children():
		if child is PlayerAbility:
			owned.append(child as PlayerAbility)
	return owned


## Put an owned `ability` in `slot`. If it's already in another slot the two slots
## swap, so one ability is never on two buttons. Returns false for a bad slot or an
## ability that isn't one of ours.
func equip(slot: int, ability: PlayerAbility) -> bool:
	if slot < 0 or slot >= _equipped.size():
		return false
	if ability == null:
		return unequip(slot)
	if ability.get_parent() != self:
		push_warning("[AbilitySlots] Can't equip %s — not owned (add_ability() it first)." % String(ability.name))
		return false
	var previous_slot: int = get_slot_of(ability)
	if previous_slot == slot:
		return true
	var displaced: PlayerAbility = _equipped[slot]
	_equipped[slot] = ability
	loadout_changed.emit(slot, ability)
	if previous_slot != -1:
		_equipped[previous_slot] = displaced
		loadout_changed.emit(previous_slot, displaced)
	if debug_log:
		print("[AbilitySlots] Slot %d ← %s" % [slot + 1, String(ability.name)])
	return true


## Empty `slot`. The ability stays owned (and finishes anything it's mid-way through).
func unequip(slot: int) -> bool:
	if slot < 0 or slot >= _equipped.size():
		return false
	if _equipped[slot] == null:
		return true
	_equipped[slot] = null
	loadout_changed.emit(slot, null)
	return true


## Grant a new ability: adopt it as an owned child (instance its scene first).
## Optionally equip it straight into `slot`. The hook a pickup calls.
func add_ability(ability: PlayerAbility, slot: int = -1) -> void:
	if ability.get_parent() != self:
		ability.input_action = &""
		add_child(ability)
	if slot >= 0:
		equip(slot, ability)
