extends Destructible
class_name Enemy

## Enemy specialization of Destructible. Adds:
##   - Activation: INACTIVE → ACTIVE by distance, by being hit, or on demand
##     (see `activation_mode`)
##   - Component setup that passes the resolved player reference to the
##     components that need one
##   - Enemy-flavored log labels (uses profile.display_name)
##
## All HP/take_damage/death-VFX behavior lives in Destructible — this
## class only adds what is enemy-specific.
##
## BaseEnemy.tscn ships the AI stack — PerceptionComponent, EnemyBrain, an empty
## `Actions` container, a NavigationAgent3D and an AttackBox — so a new enemy
## gets a working brain for free and only has to fill in its own actions. An
## enemy with no actions is unaffected: the brain stays in WANDER and leaves the
## body to its MovementPattern.
##
## WeaponComponent is deliberately NOT on the base. Ranged fire is one enemy's
## choice, not a property of enemies, so an enemy that shoots adds the component
## itself — the lookup below stays so that still wires up when it does.

## How this enemy wakes up.
##   DISTANCE — the player gets within `activation_distance`. The default.
##   BUMP     — it stays dormant until something HITS it. The first hit wakes it
##              and still deals its damage.
##   MANUAL   — nothing wakes it automatically; a cutscene or another script calls
##              activate().
enum Activation { DISTANCE, BUMP, MANUAL }

## What kind of creature this is (`resources/creatures/`). Optional; only names
## it for now.
@export var profile: CreatureProfile
@export var activation_mode: Activation = Activation.DISTANCE
## HORIZONTAL reach at which the player wakes this enemy. DISTANCE mode only.
@export var activation_distance: float = 45.0
## Vertical half-height of that reach: the player must be within this many units
## above OR below. DISTANCE mode only.
##
## Together these make the trigger a CYLINDER rather than a sphere, and the two
## axes want completely different numbers. Horizontal reach is about how much of a
## room a creature owns — tens of units. Vertical reach is about which FLOOR you
## are on, which is a much shorter distance and is really a yes/no question.
##
## A sphere could not express that: one radius had to serve both, so a drop
## between floors ate into the horizontal reach and the same number meant
## different things depending on how vertical that part of the level was. Dropping
## the height check entirely is worse still — it makes the trigger an infinite
## column, so standing on a balcony wakes everything in the basement.
@export var activation_height: float = 10.0

## The group this creature fights as part of — shared sighting, ring spacing and
## attack turn-taking. Empty = it fights alone, which is a complete and safe way
## for an enemy to behave, not a broken one.
##
## ASSIGNED, NEVER DISCOVERED. The brain used to fall back to the first node in
## the "enemy_coordinator" group, which quietly made a level's encounters into one
## encounter: every creature in the scene joined whichever coordinator happened to
## come first, so two fights in different rooms shared attack slots and recruited
## each other through shared sighting. A level cannot have two independent groups
## unless membership is stated rather than inferred.
##
## It lives HERE, on the root, rather than on the EnemyBrain child, because this
## is the node you have selected when you place a creature in a level. The
## `@export_node_path` annotation still gives the Inspector a node PICKER, so
## there is no path to type or get wrong.
##
## A NodePath rather than a directly-exported `EnemyCoordinator` reference: an
## exported Node is stored by the editor through a conversion this project cannot
## author by hand, so a scene edited outside the editor silently loads it as null.
## A NodePath is resolved explicitly below and behaves identically either way.
@export_node_path("Node") var coordinator_path: NodePath

@export_group("Idle")
## What this one does before it notices the player, and after losing them. Empty =
## the creature's own (set on its MovementComponent). `stand_still.tres` makes it
## guard its spot; the options are in `objects/enemy/movement/`.
@export var idle_movement: MovementPattern
## A Path3D in the level to patrol. Setting this is enough: it wins over the
## creature's own idle. For another speed or pause, also give `idle_movement` a
## PatrolMovement.
@export_node_path("Path3D") var patrol_path: NodePath
@export_group("")

const DEFAULT_PATROL: MovementPattern = preload("res://objects/enemy/movement/patrol.tres")

## Position and facing when it woke up — for a placed enemy, where it was placed.
## Wanderers keep near it and guards return to it.
var home_transform: Transform3D = Transform3D.IDENTITY

## Resolved from `coordinator_path` on ready. Null means this creature fights alone.
var coordinator: Node = null

# Component references kept here so we can call setup(player) on them. The base
# class handles broadcast set_active() via duck-typed dispatch, so it doesn't
# need these refs.
@onready var _movement: MovementComponent = get_node_or_null("MovementComponent")
@onready var _weapon: WeaponComponent = get_node_or_null("WeaponComponent")


## The group this creature belongs to, or null if it fights alone. Read by
## EnemyBrain; exposed as a method so the brain can stay duck-typed about its host.
##
## Resolves ON DEMAND rather than trusting _ready() to have run. Godot readies
## CHILDREN BEFORE PARENTS, so the brain's own _setup() asks this question before
## Enemy._ready() has had a chance to answer it — an eager-only resolve leaves
## every brain thinking it is solo, which is a silent failure rather than a loud
## one. The whole tree exists by the time any _ready fires, so the path is
## resolvable here whoever asks first.
func get_coordinator() -> Node:
	if coordinator == null and coordinator_path != NodePath():
		coordinator = get_node_or_null(coordinator_path)
	return coordinator


func _ready() -> void:
	add_to_group("enemy")

	# Usually already resolved by the brain asking first; harmless either way.
	get_coordinator()

	# Enemies wait to activate; obstacles/projectiles use the default ACTIVE.
	state = State.INACTIVE

	super._ready()

	# Components are reachable now; wire them with the resolved player ref.
	if _movement:
		_movement.setup(_player)
		_movement.set_pattern(_choose_idle_movement())
	if _weapon:
		_weapon.setup(_player)

	if debug_log:
		print("[%s] Spawned (HP %d/%d), waiting to activate within %.0fu." % [_label(), hp, max_hp, activation_distance])


## The Path3D this enemy patrols, or null.
func get_patrol_path() -> Path3D:
	return get_node_or_null(patrol_path) as Path3D if patrol_path != NodePath() else null


func _choose_idle_movement() -> MovementPattern:
	if patrol_path != NodePath():
		if get_patrol_path() == null:
			push_warning("[%s] patrol_path '%s' isn't a Path3D." % [_label(), String(patrol_path)])
		else:
			return idle_movement if idle_movement is PatrolMovement else DEFAULT_PATROL
	return idle_movement if idle_movement else _movement.pattern


func _physics_process(_delta: float) -> void:
	# The only work here is the INACTIVE → ACTIVE proximity check; once ACTIVE the
	# components run themselves. Other modes wake on an event, not on a poll.
	if state != State.INACTIVE or activation_mode != Activation.DISTANCE:
		return
	if not _player:
		_player = _resolve_player()
		return
	# A CYLINDER: horizontal reach and vertical band tested separately, because
	# "how far across the room" and "which floor" are different questions that want
	# different numbers. Height first — it is the cheaper test and rejects the
	# common case of a creature stacked above or below on another level.
	var to_player: Vector3 = _player.global_position - global_position
	if absf(to_player.y) > activation_height:
		return
	to_player.y = 0.0
	if to_player.length() <= activation_distance:
		activate()


## Wake this enemy. Public so a cutscene, a trigger or another creature can do it
## (MANUAL mode), and idempotent.
func activate() -> void:
	if state != State.INACTIVE:
		return
	state = State.ACTIVE
	home_transform = global_transform
	_dispatch_active(true)
	_on_activated()
	if debug_log:
		print("[%s] Activated." % _label())


## Override for what waking up LOOKS like — a mushroom springing up to reveal its
## stalk, a blob unfurling. Called after the components are live.
func _on_activated() -> void:
	pass


# --- Overrides -------------------------------------------------------------

## In BUMP mode the first hit is the wake-up call, and it still lands its damage.
func take_damage(amount: int, is_blast: bool = false) -> void:
	if state == State.INACTIVE and activation_mode == Activation.BUMP:
		activate()
	super.take_damage(amount, is_blast)

## Enemies (unlike bare Destructibles) feed the enemy hit-feedback channel.
func _report_damage(amount: int) -> void:
	Events.enemy_damaged.emit(amount)
	Events.enemy_hp_changed.emit(hp, max_hp)


func _label() -> String:
	var dn: String = profile.display_name if profile and profile.display_name != "" else String(name)
	return "Enemy:" + dn
