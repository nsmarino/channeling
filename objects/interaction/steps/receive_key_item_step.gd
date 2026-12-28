extends InteractionStep
class_name ReceiveKeyItemStep

## The player is handed a key item: adds `item` to the Inventory, sets a flag and
## plays a sound. Nothing in the world changes; for an item lying in the level use
## PickupStep, which does this and then removes the item's scene.
##
## The opposite of UseKeyItemStep, where the player gives an item away.
##
## The flag (`got_<id>` by default) stops it being received twice, even once the
## item has been used up. Use the same flag as `unless_flag` on this Interaction
## and `required_flag` on a follow-up one, so the conversation moves on.

## The item to receive.
@export var item: KeyItem
## Flag set when the item is received ("" = got_<item id>).
@export var got_flag: StringName = &""
## Played when the item is received. Defaults to the shared pickup sound; set
## another per item, or clear it for silence.
@export var sound: AudioStream = preload("res://assets/sounds/clothing-rustle.wav")
@export_range(-40.0, 12.0, 0.5, "suffix:dB") var sound_volume_db: float = 0.0


func run(_interaction: Interaction) -> void:
	if item == null:
		push_warning("[ReceiveKeyItemStep] %s: no KeyItem set." % get_path())
		return
	if GameManager.has_flag(_flag()):
		return
	_receive()


func _receive() -> void:
	Inventory.add(item)
	GameManager.set_flag(_flag())
	_play_sound()


## Non-positional, and parented to the tree root rather than this step: a
## PickupStep's scene is hidden now and freed when the Interaction ends, which
## would cut the sound off.
func _play_sound() -> void:
	if sound == null:
		return
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = sound
	player.volume_db = sound_volume_db
	get_tree().root.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func _flag() -> StringName:
	if not got_flag.is_empty():
		return got_flag
	if item and not item.id.is_empty():
		return StringName("got_%s" % item.id)
	return &""
