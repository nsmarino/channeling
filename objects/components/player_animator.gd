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

# Add new states at the END: the weapon lists save these numbers.
enum State { IDLE, ATTACK_BOUNCE, HURT_BOUNCE, DASH, FALLEN, RUN }

@export_group("Clips")
@export var idle_clip: StringName = &"Idle"
@export var run_clip: StringName = &"RunCycle"
@export var dash_clip: StringName = &"DashForward"
@export var attack_bounce_clip: StringName = &"AttackBounce"
@export var hurt_bounce_clip: StringName = &"HurtBounce"
@export var fallen_clip: StringName = &"Fallen"

@export_group("Blend")
## Crossfade INTO each pose. The bounces and the dash last about 0.2 s, so theirs
## must be short to be seen at all.
@export_range(0.0, 1.0, 0.01, "suffix:s") var idle_blend: float = 0.15
@export_range(0.0, 1.0, 0.01, "suffix:s") var run_blend: float = 0.12
@export_range(0.0, 1.0, 0.01, "suffix:s") var dash_blend: float = 0.05
@export_range(0.0, 1.0, 0.01, "suffix:s") var bounce_blend: float = 0.06
@export_range(0.0, 1.0, 0.01, "suffix:s") var fallen_blend: float = 0.2

@export_group("Run")
## Horizontal speed (m/s) above which a grounded player runs.
@export_range(0.05, 5.0, 0.05, "suffix:m/s") var run_threshold: float = 0.6
## Ground speed the run clip was animated at: how far a planted foot travels,
## over how long it is planted. Playback scales by actual speed / this, so the
## feet grip the floor. Feet slide backward = raise it; forward = lower it.
@export_range(0.5, 15.0, 0.1, "suffix:m/s") var run_clip_speed: float = 4.5
## Slowest and fastest the run may play, whatever the speed.
@export var run_playback_range: Vector2 = Vector2(0.6, 1.8)
## Seconds the run survives leaving the ground, so a bump or a stair doesn't
## flicker to Idle.
@export_range(0.0, 0.5, 0.01, "suffix:s") var run_air_grace: float = 0.1

@export_group("Weapons")
## Poses the weapon is in hand for. In any other it is slung on the back. Add an
## entry and pick the pose.
@export var draw_weapons_in: Array[State] = [State.DASH, State.ATTACK_BOUNCE, State.HURT_BOUNCE]
## Abilities that also put it in hand while busy, for moves with no pose of their own.
@export var draw_weapons_for: Array[NodePath] = [^"../AbilitySlots/SpinSlash"]
## Poses the weapon is not shown in at all. Beats the two above.
@export var hide_weapons_in: Array[State] = [State.FALLEN]
## Seconds it stays in hand after the move ends, so a quick dash doesn't flicker.
@export_range(0.0, 2.0, 0.01, "suffix:s") var sheathe_delay: float = 0.25
## The sockets shown while in hand, and while slung. Each holds its own copy of the
## weapon, so whatever hangs there goes with them.
@export var weapon_paths: Array[NodePath] = [^"../Model/HalberdSocket"]
@export var back_weapon_paths: Array[NodePath] = [^"../Model/HalberdBackSocket"]

@export_group("Nodes")
## The model's AnimationPlayer, relative to this component.
@export var animation_player_path: NodePath = ^"../Model/eu/AnimationPlayer"
@export var dash_path: NodePath = ^"../DashAbility"

## Print every state change.
@export var debug_log: bool = false

var state: State = State.IDLE

var _ap: AnimationPlayer = null
var _dash: Node = null
var _body: CharacterBody3D = null
# Seconds since the player last touched the ground.
var _air_time: float = 0.0
# Seconds left before the weapon goes back on the back.
var _sheathe_left: float = 0.0
# Pose a cutscene is holding (-1 = none). See hold_state().
var _held: int = -1


func _setup() -> void:
	_ap = get_node_or_null(animation_player_path) as AnimationPlayer
	_dash = get_node_or_null(dash_path)
	_body = host as CharacterBody3D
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
	_update_weapons(0.0)


func _physics_process(delta: float) -> void:
	if _body:
		_air_time = 0.0 if _body.is_on_floor() else _air_time + delta
	_enter(_pick_state(), -1.0)
	_ap.speed_scale = _playback_speed()
	_update_weapons(delta)


## Hold a pose whatever the player is doing, for a cutscene. Snaps to it. Whoever
## calls this must call release_state().
func hold_state(s: State) -> void:
	_held = s
	_enter(s, 0.0)
	_snap_weapons()


## Back to choosing the pose from what the player is doing. Snaps too.
func release_state() -> void:
	_held = -1
	_enter(_pick_state(), 0.0)
	_snap_weapons()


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
	if _is_running():
		return State.RUN
	return State.IDLE


func _ground_speed() -> float:
	var driven: float = _driven_speed()
	if driven >= 0.0:
		return driven
	return Vector2(_body.velocity.x, _body.velocity.z).length() if _body else 0.0


func _is_running() -> bool:
	# A puppeted body doesn't run its own floor check, so don't ask it.
	var grounded: bool = _air_time <= run_air_grace or _driven_speed() >= 0.0
	return _body != null and grounded and _ground_speed() > run_threshold


## Speed a cutscene is walking the player at, or < 0 when none is.
func _driven_speed() -> float:
	return float(_body.call("get_driven_speed")) if _body else -1.0


## The run keeps pace with the player; every other clip plays as authored.
func _playback_speed() -> float:
	if state != State.RUN or run_clip_speed <= 0.0:
		return 1.0
	return clampf(_ground_speed() / run_clip_speed, run_playback_range.x, run_playback_range.y)


func _show(s: State, blend: float) -> void:
	var clip: StringName = _clip_of(s)
	if not _ap.has_animation(clip):
		clip = idle_clip
	if _ap.has_animation(clip):
		_ap.play(clip, blend)


## In hand at once, back on the back after `sheathe_delay`, or hidden.
func _update_weapons(delta: float) -> void:
	var hidden: bool = state in hide_weapons_in
	if hidden:
		_sheathe_left = 0.0
	elif _wants_weapon():
		_sheathe_left = sheathe_delay
	else:
		_sheathe_left = maxf(_sheathe_left - delta, 0.0)
	var in_hand: bool = _wants_weapon() or _sheathe_left > 0.0
	_set_shown(weapon_paths, in_hand and not hidden)
	_set_shown(back_weapon_paths, not in_hand and not hidden)


## Skip the delay, for a cutscene that snaps to a pose.
func _snap_weapons() -> void:
	_sheathe_left = 0.0
	_update_weapons(0.0)


func _wants_weapon() -> bool:
	if state in draw_weapons_in:
		return true
	for path: NodePath in draw_weapons_for:
		var ability: Node = get_node_or_null(path)
		if ability and bool(ability.call("is_busy")):
			return true
	return false


func _set_shown(paths: Array[NodePath], shown: bool) -> void:
	for path: NodePath in paths:
		var socket := get_node_or_null(path) as Node3D
		if socket:
			socket.visible = shown


func _clip_of(s: State) -> StringName:
	match s:
		State.RUN:
			return run_clip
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
		State.RUN:
			return run_blend
		State.DASH:
			return dash_blend
		State.ATTACK_BOUNCE, State.HURT_BOUNCE:
			return bounce_blend
		State.FALLEN:
			return fallen_blend
	return idle_blend
