extends Area3D
class_name Portal

## A doorway to another location. Walk into it and Main swaps the active location
## for `target_scene`, arriving at the spawn named `target_spawn`.
##
## WHY A FILE PATH, NOT A PackedScene. Two locations that link to each other would
## each hold a PackedScene of the other, and loading either would load both,
## forever — a cyclic resource load. A path is resolved only when the player
## actually walks through.
##
## SPAWNS ARE LOOKED UP BY NAME, anywhere in the target location, so a location can
## have as many entry points as it has portals: name a Marker3D "FromCave" and
## point the cave's portal at "FromCave". The marker's -Z is the way the player
## faces on arrival — aim it AWAY from the return portal.
##
## ARMING. A portal ignores the player until it has seen them OUTSIDE it, so a
## spawn placed inside (or overlapping) a return portal can't bounce you straight
## back. Area overlaps are only populated after the first physics step, so "outside"
## means absent for a couple of consecutive frames, not merely on the first one.
##
## Polled rather than signal-driven, matching TriggerRegion.

## The location this portal leads to.
@export_file("*.tscn") var target_scene: String = ""
## Name of the node in the target location to arrive at (a Marker3D, by convention).
@export var target_spawn: StringName = &"PlayerSpawn"
## Shown at the bottom of the screen while the player stands in front of the portal,
## e.g. "To Lower Gatehouse" (the HUD's PortalLabel). Empty = no label.
@export var label_text: String = ""
## How close the player must be for the label to show (metres, from this node). A
## PortalGate's trigger already starts about 3 m in front of its Portal node, so
## leave a few metres on top of that.
@export_range(0.5, 20.0, 0.1) var label_distance: float = 8.0
## Group a body must belong to to use the portal.
@export var target_group: StringName = &"player"

## Consecutive frames the player must be absent before the portal arms.
const ARM_FRAMES: int = 2

var _armed: bool = false
var _absent_frames: int = 0


## Collision layer the player body is on (project layer 2, "player").
const PLAYER_LAYER_BIT: int = 1 << 1


## Default to "detect the player, be detected by nothing". Area3D's own default
## (layer 1, mask 1) never sees the player, so one made from a bare Area3D with
## this script attached would silently never fire. Runs before the scene's saved
## properties are applied, so a mask set in the Inspector still wins.
func _init() -> void:
	collision_layer = 0
	collision_mask = PLAYER_LAYER_BIT


func _ready() -> void:
	add_to_group(&"portal")
	monitoring = true
	var label := get_node_or_null(^"Label3D") as Label3D
	if label:
		label.text = "→ %s\n%s" % [target_scene.get_file().get_basename(), target_spawn]
	if collision_mask & PLAYER_LAYER_BIT == 0:
		push_warning("[Portal] %s: collision_mask doesn't include the player layer (2), so the player can never trigger it." % get_path())


func _physics_process(_delta: float) -> void:
	var player: Node3D = _find_target()
	if player == null:
		_absent_frames += 1
		if _absent_frames >= ARM_FRAMES:
			_armed = true
		return
	_absent_frames = 0
	if not _armed:
		return
	# Something owns the player's transform (a Power Dive, being swallowed). Its
	# owner may live in THIS location and be freed by the swap, leaving the player
	# frozen with nobody to release them — so don't travel mid-move.
	if player.has_method("is_scripted_move_claimed") and bool(player.call("is_scripted_move_claimed")):
		return
	if player.has_method("is_dead") and bool(player.call("is_dead")):
		return
	_travel()


func _travel() -> void:
	if target_scene.is_empty():
		push_warning("[Portal] %s has no target_scene." % name)
		_armed = false
		return
	var main: Node = get_tree().current_scene
	if not main.has_method("travel"):
		push_warning("[Portal] Current scene can't travel — run main.tscn.")
		_armed = false
		return
	_armed = false
	main.call("travel", target_scene, target_spawn)


## True while `player` is within `label_distance` and facing the portal, from either
## side. Facing matters on arrival: you step out next to the return portal with your
## back to it, and its label shouldn't greet you.
func is_in_front(player: Node3D) -> bool:
	var to_portal: Vector3 = global_position - player.global_position
	if to_portal.length() > label_distance:
		return false
	to_portal.y = 0.0
	var facing_node: Node3D = player
	if player.has_method("get_facing_node"):
		facing_node = player.call("get_facing_node") as Node3D
	return to_portal.dot(-facing_node.global_basis.z) > 0.0


func _find_target() -> Node3D:
	for body: Node3D in get_overlapping_bodies():
		if body.is_in_group(target_group):
			return body
	return null
