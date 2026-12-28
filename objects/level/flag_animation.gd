extends Node
class_name FlagAnimation

## Plays an AnimationPlayer clip when a GameManager flag is set: a gate opening, a
## bridge lowering. The clip's last frame is how things look from then on.
##
## State, like FlagSpawner: when the flag changes during play the clip plays, but
## if it is already set on load the clip jumps to its end, so an opened gate is
## simply open after a restart or a portal trip. Clearing the flag plays the clip
## backwards. Pair it with FlagDisableCollision to open the way as well.
##
## For a one-off gesture nobody needs to remember, use an AnimationStep instead.

@export var flag: StringName = &""
@export var animation_player: NodePath
@export var animation: StringName = &""


func _ready() -> void:
	Events.flag_changed.connect(_on_flag_changed)
	if not flag.is_empty() and GameManager.has_flag(flag):
		var ap: AnimationPlayer = _player()
		if ap:
			ap.play(animation)
			ap.seek(ap.get_animation(animation).length, true)


func _on_flag_changed(changed: StringName, value: bool) -> void:
	if flag.is_empty() or changed != flag:
		return
	var ap: AnimationPlayer = _player()
	if ap == null:
		return
	if value:
		ap.play(animation)
	else:
		ap.play_backwards(animation)


func _player() -> AnimationPlayer:
	var ap := get_node_or_null(animation_player) as AnimationPlayer
	if ap == null or not ap.has_animation(animation):
		push_warning("[FlagAnimation] %s: no clip '%s' on '%s'." % [name, animation, animation_player])
		return null
	return ap
