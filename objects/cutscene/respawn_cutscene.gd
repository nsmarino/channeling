extends Node3D
class_name RespawnCutscene

## The short scene that plays when the player comes back after dying: from black,
## a shot down onto them floating facedown; to black; back in on them standing in
## the same place, in control.
##
## Put one under the spawn marker that Main's `respawn_spawn` names. This node's
## own position is where the body floats (its -Z is where the head points), so set
## its height to the water's surface. The Camera child is the overhead shot. The
## player stands on the ground straight below.
##
## Main calls play() with the screen already black. A location without one of
## these just fades in.

## Black before the first shot, while the level settles.
@export_range(0.0, 3.0, 0.05, "suffix:s") var black_before: float = 0.3
@export_range(0.0, 5.0, 0.05, "suffix:s") var float_fade_in: float = 1.0
## How long the floating shot holds between its two fades.
@export_range(0.0, 10.0, 0.05, "suffix:s") var float_hold: float = 1.2
@export_range(0.0, 5.0, 0.05, "suffix:s") var float_fade_out: float = 0.7
## Black between floating and standing.
@export_range(0.0, 3.0, 0.05, "suffix:s") var black_between: float = 0.4
## Control returns as this fade starts.
@export_range(0.0, 5.0, 0.05, "suffix:s") var stand_fade_in: float = 0.7

## Hide the HUD until the player is standing.
@export var hide_hud: bool = true

@export_group("Nodes")
@export var camera_path: NodePath = ^"Camera"
## How far below this node to look for ground to stand on.
@export var ground_reach: float = 10.0
@export_flags_3d_physics var ground_mask: int = 65

var _running: bool = false


func _ready() -> void:
	add_to_group(&"respawn_cutscene")


func play(player: CharacterBody3D) -> void:
	if _running:
		return
	_running = true
	var camera := get_node_or_null(camera_path) as Camera3D
	var animator := player.get_node_or_null(^"PlayerAnimator") as PlayerAnimator

	Events.cutscene_started.emit()
	if hide_hud:
		Cinematic.hide_hud(self, 0.0)
	player.call("begin_scripted_move", self)
	player.call("place_at", global_transform)
	if animator:
		animator.hold_state(PlayerAnimator.State.FALLEN)
	if camera:
		camera.current = true

	await _wait(black_before)
	Cinematic.fade_in(float_fade_in)
	await _wait(float_fade_in + float_hold)
	Cinematic.fade_out(float_fade_out)
	await _wait(float_fade_out)

	player.call("place_at", _standing_transform(player))
	if animator:
		animator.release_state()
	await _wait(black_between)

	player.call("end_scripted_move", self)
	_running = false
	Cinematic.show_hud(self, 0.0)  # still black: it fades in with the picture
	# Gives the view back to the player's camera along with control.
	Events.cutscene_finished.emit()
	Cinematic.fade_in(stand_fade_in)


## Timers rather than the fades' own tweens: another fade can replace a tween, and
## its `finished` would then never come.
func _wait(seconds: float) -> void:
	await get_tree().create_timer(maxf(seconds, 0.001), false).timeout


func _standing_transform(player: CharacterBody3D) -> Transform3D:
	var xform: Transform3D = global_transform
	var query := PhysicsRayQueryParameters3D.create(
		global_position, global_position + Vector3.DOWN * ground_reach, ground_mask,
		[player.get_rid()])
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		xform.origin = hit["position"]
	return xform


## Restarted mid-scene: Cinematic outlives us, so don't leave the screen black.
func _exit_tree() -> void:
	if _running:
		Cinematic.clear_fade()
