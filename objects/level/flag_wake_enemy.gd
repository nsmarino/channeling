extends Node
class_name FlagWakeEnemy

## Keeps an enemy asleep until a GameManager flag is set, so a cutscene can stage
## it. Set the enemy's `activation_mode` to MANUAL; once the flag is set it goes
## back to waking by distance, like any other.
##
## State, like FlagSpawner: a flag already set on load wakes it too, so the enemy
## still works after a restart, when the cutscene won't play again.
##
## The flag is also set by hitting the enemy, or by entering `wake_region` (the way
## in that misses the cutscene), so it can't be left standing there. Give the
## cutscene `unless_flag` with the same flag, and an EventStep that sets it.

@export_node_path("CharacterBody3D") var enemy: NodePath
@export var flag: StringName = &""
## Optional TriggerRegion: walking in sets the flag. Keep it clear of the cutscene's
## own volume, or whichever is reached first wins.
@export_node_path("Area3D") var wake_region: NodePath


func _ready() -> void:
	var target := get_node_or_null(enemy) as Enemy
	if target == null or flag.is_empty():
		push_warning("[FlagWakeEnemy] %s: needs an Enemy and a flag." % name)
		return
	if GameManager.has_flag(flag):
		_wake()
		return
	Events.flag_changed.connect(_on_flag_changed)
	target.hit.connect(func(_amount: int) -> void: GameManager.set_flag(flag))
	var region := get_node_or_null(wake_region) as TriggerRegion
	if region:
		region.player_entered.connect(func() -> void: GameManager.set_flag(flag))


func _on_flag_changed(changed: StringName, value: bool) -> void:
	if value and changed == flag:
		_wake()


func _wake() -> void:
	var target := get_node_or_null(enemy) as Enemy
	if target:
		target.activation_mode = Enemy.Activation.DISTANCE
