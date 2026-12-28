extends Node3D
class_name FlagSpawner

## Instances `scene` as a child while every one of `flags` is true in GameManager —
## the ember in the nest once it's been given, a waterway restored once both of its
## waystones are repaired.
##
## State, not an event: it checks on load as well as when a flag changes
## (Events.flag_changed), so what appeared is still there after a restart or a
## portal round trip. Clearing any of the flags removes it again.
##
## If the scene's root has a `play_appear()` method, it is called when the scene
## appears during play, but not on load: an entrance is seen once, and afterwards
## the thing is just there.

@export var scene: PackedScene
## Every one of these must be set for `scene` to be present, in any order.
@export var flags: Array[StringName] = []

var _spawned: Node = null


func _ready() -> void:
	Events.flag_changed.connect(_on_flag_changed)
	_sync(_all_set())


func _on_flag_changed(changed: StringName, _value: bool) -> void:
	if changed in flags:
		_sync(_all_set(), true)


func _all_set() -> bool:
	return flags.all(func(f: StringName) -> bool: return GameManager.has_flag(f))


func _sync(present: bool, during_play: bool = false) -> void:
	if flags.is_empty() or scene == null:
		return
	if present and not is_instance_valid(_spawned):
		_spawned = scene.instantiate()
		add_child(_spawned)
		if during_play and _spawned.has_method(&"play_appear"):
			_spawned.call(&"play_appear")
	elif not present and is_instance_valid(_spawned):
		_spawned.queue_free()
		_spawned = null
