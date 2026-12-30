extends Component
class_name PlayerAnimator

## Picks the player's pose. Each physics frame it asks what the player is doing,
## takes the FIRST match from _pick_state(), and crossfades to that state's clip.
##
## Nothing is told to play or stop a clip: the state is worked out fresh every
## frame, so a pose ends when its reason does and can't be left stuck by a move
## that was cut short. This is the only thing that should drive the player's
## AnimationPlayer (a cutscene's playback track aside).
##
## To add a state: a State entry, its line in _pick_state() (order = priority), and
## its clip and blend in _clip_of() / _blend_of(). When walking and jumping need
## blendspaces, replace _show() with an AnimationTree; the choosing stays.
##
## One-frame poses must be imported as LOOPING, or Godot ends the clip after a
## frame or two and the crossfade snaps.

signal state_changed(state: State)

enum State { IDLE, ATTACK_BOUNCE, HURT_BOUNCE, DASH, FALLEN }

@export_group("Clips")
@export var idle_clip: StringName = &"Idle"
@export var dash_clip: StringName = &"DashForward"
@export var attack_bounce_clip: StringName = &"AttackBounce"
@export var hurt_bounce_clip: StringName = &"HurtBounce"
@export var fallen_clip: StringName = &"Fallen"

@export_group("Blend")
## Crossfade INTO each pose. The bounces and the dash last about 0.2 s, so theirs
## must be short to be seen at all.
@export_range(0.0, 1.0, 0.01, "suffix:s") var idle_blend: float = 0.15
@export_range(0.0, 1.0, 0.01, "suffix:s") var dash_blend: float = 0.05
@export_range(0.0, 1.0, 0.01, "suffix:s") var bounce_blend: float = 0.06
@export_range(0.0, 1.0, 0.01, "suffix:s") var fallen_blend: float = 0.2

@export_group("Weapons")
## Poses the weapons are hidden in. Add an entry and pick the pose.
@export var hide_weapons_in: Array[State] = [State.FALLEN]
## What gets hidden: the sockets, so whatever weapon hangs there goes with them.
@export var weapon_paths: Array[NodePath] = [^"../Model/HalberdSocket"]

@export_group("Nodes")
## The model's AnimationPlayer, relative to this component.
@export var animation_player_path: NodePath = ^"../Model/eu/AnimationPlayer"
@export var dash_path: NodePath = ^"../DashAbility"

## Print every state change.
@export var debug_log: bool = false

var state: State = State.IDLE

var _ap: AnimationPlayer = null
var _dash: Node = null
# Pose a cutscene is holding (-1 = none). See hold_state().
var _held: int = -1


func _setup() -> void:
	_ap = get_node_or_null(animation_player_path) as AnimationPlayer
	_dash = get_node_or_null(dash_path)
	if _ap == null:
		push_warning("[PlayerAnimator] No AnimationPlayer at '%s'." % animation_player_path)
		set_physics_process(false)
		return
	var missing: PackedStringArray = []
	for s: State in State.values():
		if not _ap.has_animation(_clip_of(s)):
			missing.append(String(_clip_of(s)))
	if not missing.is_empty():
		push_warning("[PlayerAnimator] The model has no clip named %s; showing '%s' instead."
			% [", ".join(missing), idle_clip])
	_show(state, 0.0)


func _physics_process(_delta: float) -> void:
	_enter(_pick_state(), -1.0)


## Hold a pose whatever the player is doing, for a cutscene. Snaps to it. Whoever
## calls this must call release_state().
func hold_state(s: State) -> void:
	_held = s
	_enter(s, 0.0)


## Back to choosing the pose from what the player is doing. Snaps too.
func release_state() -> void:
	_held = -1
	_enter(_pick_state(), 0.0)


## Switch to `next`; a negative blend means that pose's own crossfade.
func _enter(next: State, blend: float) -> void:
	if next == state or _ap == null:
		return
	if debug_log:
		print("[PlayerAnimator] %s -> %s" % [State.keys()[state], State.keys()[next]])
	state = next
	_show(state, blend if blend >= 0.0 else _blend_of(state))
	state_changed.emit(state)


## The table: first match wins.
func _pick_state() -> State:
	if _held >= 0:
		return _held as State
	if bool(host.call("is_dead")):
		return State.FALLEN
	if _dash and bool(_dash.call("is_busy")):
		return State.DASH
	match StringName(host.call("get_bounce")):
		&"hurt":
			return State.HURT_BOUNCE
		&"attack":
			return State.ATTACK_BOUNCE
	return State.IDLE


func _show(s: State, blend: float) -> void:
	var clip: StringName = _clip_of(s)
	if not _ap.has_animation(clip):
		clip = idle_clip
	if _ap.has_animation(clip):
		_ap.play(clip, blend)
	for path: NodePath in weapon_paths:
		var weapon := get_node_or_null(path) as Node3D
		if weapon:
			weapon.visible = s not in hide_weapons_in


func _clip_of(s: State) -> StringName:
	match s:
		State.DASH:
			return dash_clip
		State.ATTACK_BOUNCE:
			return attack_bounce_clip
		State.HURT_BOUNCE:
			return hurt_bounce_clip
		State.FALLEN:
			return fallen_clip
	return idle_clip


func _blend_of(s: State) -> float:
	match s:
		State.DASH:
			return dash_blend
		State.ATTACK_BOUNCE, State.HURT_BOUNCE:
			return bounce_blend
		State.FALLEN:
			return fallen_blend
	return idle_blend
