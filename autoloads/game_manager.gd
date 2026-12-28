extends Node

## Holds scene references for active systems (the player navigator, level roots)
## and owns level restart — triggered by player death, falling off the map, or
## the `Restart` input action (R / gamepad Back).
##
## Lives in an autoload so it survives `reload_current_scene()`; the reloaded
## scene re-registers its navigator via `register_navigator`.

## Written by the Play From Here editor plugin (addons/play_from_here) with a
## world position, immediately before it runs the scene. Consumed and deleted
## here on startup, so a normal run is never affected by a stale file.
const PLAY_FROM_HERE_FILE: String = "user://play_from_here.cfg"

## Flags computed from other flags (see FlagRule). Edit the .tres to add one.
const FLAG_RULES: FlagRules = preload("res://resources/flags/flag_rules.tres")

## Restart the current scene when the registered navigator drops below this Y.
@export var fall_limit_y: float = -50.0
## Disable to opt out of the fall-off-map check (e.g. for a flying player).
@export var fall_check_enabled: bool = true

## `fall_limit_y` as set in the Inspector. A Location may override the live value
## while it's loaded; Main puts this back when the next one doesn't.
var default_fall_limit_y: float = 0.0

var navigator: CharacterBody3D = null
var overworld_root: Node = null
var overworld_lighting: Node = null

# Guards against re-triggering a restart while the scene is reloading.
var _restart_pending: bool = false

# Play From Here override, held for the whole session (see _consume_spawn_override).
var _spawn_override: Vector3 = Vector3.ZERO
var _has_spawn_override: bool = false

## The location Main should load in place of its `active_scene` ("" if none).
## Set by Play From Here at launch and by every portal trip, and held for the
## session, so a restart reloads the location you were last in.
var location_override: String = ""
## Spawn node to arrive at in `location_override` ("" = Main's default). Set by
## portals, so dying after a trip puts you back at the door you came through.
var spawn_name_override: StringName = &""

## Story / world-state flags, set by interactions (EventStep) and read by anything
## that cares ("talked_to_archivist"). Held for the session like the overrides
## above, so a restart doesn't forget a conversation — but not saved to disk.
var flags: Dictionary[StringName, bool] = {}


func _ready() -> void:
	print("[GameManager] Initialized")
	default_fall_limit_y = fall_limit_y
	_consume_spawn_override()
	Events.player_killed.connect(restart_level)


## Pick up a Play From Here point, if the editor plugin left one.
##
## Deleted immediately but kept in memory for the rest of the process. Both halves
## of that matter: deleting means the next ordinary run spawns normally, and
## keeping it means DYING PUTS YOU BACK WHERE YOU WERE TESTING rather than at the
## level start — which is the whole point of playing from a spot.
func _consume_spawn_override() -> void:
	if not FileAccess.file_exists(PLAY_FROM_HERE_FILE):
		return

	var cfg := ConfigFile.new()
	if cfg.load(PLAY_FROM_HERE_FILE) == OK:
		_spawn_override = cfg.get_value("spawn", "position", Vector3.ZERO)
		_has_spawn_override = true
		location_override = cfg.get_value("spawn", "scene", "")
		print("[GameManager] Play From Here: spawning at %s" % str(_spawn_override))

	var dir := DirAccess.open("user://")
	if dir:
		dir.remove(PLAY_FROM_HERE_FILE.get_file())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"restart"):
		restart_level()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not fall_check_enabled or _restart_pending:
		return
	if is_instance_valid(navigator) and navigator.global_position.y < fall_limit_y:
		restart_level()


## Reload the current scene from scratch. Safe to call from multiple sources in
## the same frame — only the first call in a reload cycle takes effect. The reload
## is deferred so it's safe to trigger from inside a physics callback (e.g. a
## projectile's body_entered killing the player), which otherwise errors on
## removing CollisionObject nodes mid-callback.
func restart_level() -> void:
	if _restart_pending:
		return
	_restart_pending = true
	navigator = null
	get_tree().call_deferred(&"reload_current_scene")


func register_navigator(nav: CharacterBody3D) -> void:
	navigator = nav
	_restart_pending = false
	# Applied on every registration, not just the first, so it survives restarts.
	if _has_spawn_override:
		nav.global_position = _spawn_override
		nav.velocity = Vector3.ZERO
	print("[GameManager] Navigator registered: %s" % nav.name)


## Remember a portal trip so a restart returns to it. Supersedes any Play From
## Here point: that point belongs to the location you just left.
func record_travel(scene_path: String, spawn_name: StringName) -> void:
	location_override = scene_path
	spawn_name_override = spawn_name
	_has_spawn_override = false


func set_flag(flag: StringName, value: bool = true) -> void:
	var changed: bool = has_flag(flag) != value
	flags[flag] = value
	if changed:
		Events.flag_changed.emit(flag, value)
		_update_derived_flags(flag)


# Re-check the rules that depend on `changed`. Goes through set_flag, so a derived
# flag announces itself like any other and can feed further rules.
func _update_derived_flags(changed: StringName) -> void:
	for rule: FlagRule in FLAG_RULES.rules:
		if changed in rule.requires:
			set_flag(rule.result, rule.requires.all(has_flag))


func has_flag(flag: StringName) -> bool:
	return flags.get(flag, false)


func register_overworld(overworld: Node) -> void:
	overworld_root = overworld
	print("[GameManager] Overworld registered: %s" % overworld.name)
