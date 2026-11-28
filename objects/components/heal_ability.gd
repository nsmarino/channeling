extends PlayerAbility
class_name HealAbility

## Convert a full bank of power into health.
##
## The exchange rate is the point: power is only earned by fighting, so healing is
## paid for by the encounter you are currently in. Costing the ENTIRE bank (10 of
## 10 by default) makes it a real decision rather than a tax — the same power buys
## two Power Dives, so topping up is always giving something else up.
##
## Refuses at full health instead of firing and wasting the bank. That is a guard
## against the player, not against the code: nothing breaks if it heals for zero,
## but silently eating ten power for nothing is indistinguishable from a bug.

## Health restored per use.
@export_range(0, 20, 1) var heal_amount: int = 3
## Refuse when it would heal for nothing. Off = you may burn the bank at full HP.
@export var block_at_full_health: bool = true

@export_group("Flash")
## The throb played on the player's model when a heal lands: one flash per
## colour, in order, each fainter than the last (`flash_falloff`). Shares the
## HitReactComponent's overlay, so a hit mid-throb replaces it with the red one.
@export var flash_colors: Array[Color] = [
	Color(0.25, 0.55, 1.0), Color(1, 1, 1), Color(0.25, 0.55, 1.0), Color(1, 1, 1)]
## Seconds per flash.
@export_range(0.02, 0.5, 0.01) var flash_duration: float = 0.11
## Peak of each flash relative to the one before it.
@export_range(0.0, 1.0, 0.05) var flash_falloff: float = 0.55
## The HitReactComponent that draws the flash, relative to the player.
@export var hit_react_node: NodePath = ^"HitReactComponent"

@export_group("Sound")
## Played on the player when a heal lands. Placeholder until a proper heal sound
## is found. Empty = silent.
@export var sound: AudioStream = preload("res://assets/sounds/gun-ready.wav")
@export_range(-40.0, 12.0, 0.5, "suffix:dB") var sound_volume_db: float = 0.0
## Random pitch spread (0.05 = ±5%).
@export_range(0.0, 0.5, 0.01) var sound_pitch_variation: float = 0.05


func _can_activate() -> bool:
	if body == null:
		return false
	if block_at_full_health and body.has_method("is_at_full_health") \
			and bool(body.call("is_at_full_health")):
		return false
	return true


func _activate() -> void:
	if body == null or not body.has_method("heal"):
		return
	var restored: int = int(body.call("heal", heal_amount))
	if restored > 0:
		Sfx.play_on(body, sound, sound_volume_db, sound_pitch_variation)
		var react := player_node(hit_react_node) as HitReactComponent
		if react:
			react.flash(flash_colors, flash_duration, flash_falloff)
	if debug_log:
		print("[%s] Healed %d" % [String(name), restored])
