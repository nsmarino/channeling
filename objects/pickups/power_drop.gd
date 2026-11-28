extends RigidBody3D
class_name PowerDrop

## A small physics pickup that pops out of an enemy on a landed bump, bounces and
## rolls along the floor, and is collected by walking into it.
##
## Physics: a sphere collider plus a bouncy PhysicsMaterial, launched with an
## upward, randomly-angled impulse. It collides ONLY with the `environment` layer,
## so the player walks through it instead of kicking it away — collection is
## handled by the PickupArea child (which scans the `player` layer) rather than by
## physical contact.
##
## Collection routes through a duck-typed `restore_energy(amount)` on the player.

## Power granted to the player on pickup.
##
## Grants POWER, not energy. Energy refills on its own, so a pickup that topped it
## up was only ever giving you back time you would have got anyway; power is the
## resource that exists solely because you took it off something, which is what
## makes a drop worth crossing a room for.
@export var power_restore: int = 1
## Seconds before it despawns uncollected. This is the pickup window.
@export var lifetime: float = 12.0
## Seconds after spawning before it can be collected — without this it would be
## grabbed instantly, since the player is right on top of the enemy it burst from.
@export var arm_delay: float = 0.35
## Seconds after spawning before physics is frozen, so a drop doesn't keep
## drifting across the floor. Much shorter than `lifetime` — it settles early and
## then just sits there, collectable, until it despawns.
@export var settle_delay: float = 2.5
## Random tumble applied on launch (radians/sec).
@export var spin: float = 6.0

@export_group("Sound")
## Played where the drop is collected. Empty = silent.
@export var pickup_sound: AudioStream = preload("res://assets/sounds/ching.mp3")
@export var pickup_sound_volume_db: float = 0.0
## Random pitch spread (0.05 = ±5%), so a burst of pickups doesn't sound identical.
@export_range(0.0, 0.5, 0.01) var pickup_pitch_variation: float = 0.05

@export_group("VFX")
## One-shot particles played where the drop is collected — the ExplosiveOrb's
## burst, in yellow. Its root should be a one-shot GPUParticles3D; it frees itself
## when done. Empty = none.
@export var collect_burst: PackedScene = preload("res://vfx/particles/PowerDropBurst.tscn")

## Speed below which the drop counts as settled. Checked at `settle_delay` so a
## drop still mid-bounce isn't frozen in mid-air.
const SETTLE_SPEED: float = 0.6
## How often to re-check once `settle_delay` has passed but it's still moving.
const SETTLE_RETRY: float = 0.25

var _launched: bool = false
var _pending_impulse: Vector3 = Vector3.ZERO

@onready var _pickup_area: Area3D = $PickupArea


func _ready() -> void:
	# Poll for the player rather than connecting body_entered: the drop bursts out
	# right where the player is standing, so they're usually ALREADY inside the
	# pickup radius when the arm delay expires. body_entered is edge-triggered and
	# would have fired (and been discarded) during that delay, leaving the drop
	# uncollectable until the player walked away and back. Same reason
	# ContactDamage polls its overlaps.
	set_physics_process(false)
	get_tree().create_timer(arm_delay).timeout.connect(_arm)
	get_tree().create_timer(settle_delay).timeout.connect(_settle)
	get_tree().create_timer(lifetime).timeout.connect(queue_free)
	# Spawner may have called launch() before we entered the tree.
	if _pending_impulse != Vector3.ZERO:
		_apply_launch(_pending_impulse)


## Pop the drop out with an impulse. Safe to call before or after the node is in
## the tree — if it's too early the impulse is stashed and applied on ready.
func launch(impulse: Vector3) -> void:
	if is_node_ready():
		_apply_launch(impulse)
	else:
		_pending_impulse = impulse


func _apply_launch(impulse: Vector3) -> void:
	if _launched:
		return
	_launched = true
	_pending_impulse = Vector3.ZERO
	linear_velocity = impulse
	angular_velocity = Vector3(
		randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
	) * spin


## Arm delay expired — start looking for the player.
func _arm() -> void:
	set_physics_process(true)


## Park the drop in place so it stops creeping around. Freezing only stops the
## body's simulation — the PickupArea keeps monitoring, so a settled drop is
## still collectable. If it's still bouncing, wait rather than freeze mid-air.
func _settle() -> void:
	if linear_velocity.length() > SETTLE_SPEED:
		get_tree().create_timer(SETTLE_RETRY).timeout.connect(_settle)
		return
	freeze = true


func _physics_process(_delta: float) -> void:
	for body: Node3D in _pickup_area.get_overlapping_bodies():
		if body.is_in_group("player"):
			_collect(body)
			return


func _collect(player: Node) -> void:
	set_physics_process(false)
	if player.has_method("add_power"):
		player.call("add_power", power_restore)
	Sfx.play_at(self, pickup_sound, global_position, pickup_sound_volume_db, pickup_pitch_variation)
	_play_collect_burst()
	queue_free()


## Spawned into the scene rather than under the drop, which is freed this frame.
func _play_collect_burst() -> void:
	var world: Node = get_tree().current_scene
	if collect_burst == null or world == null:
		return
	var burst := collect_burst.instantiate() as GPUParticles3D
	if burst == null:
		push_warning("[PowerDrop] collect_burst's root isn't a GPUParticles3D.")
		return
	world.add_child(burst)
	burst.global_position = global_position
	burst.finished.connect(burst.queue_free)
	burst.restart()
