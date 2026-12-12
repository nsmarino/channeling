extends RigidBody3D
class_name ExplosiveOrb

## A small glowing orb the player tosses (TossExplosiveAbility). It flies and
## bounces exactly like a PowerDrop — a physics sphere that collides only with the
## `environment` layer — but instead of despawning when its time is up it
## DETONATES: every enemy whose HitBox is inside `BlastArea` takes `damage`.
##
## Damage goes through HitBox.receive_hit(), the same entry point bumps and
## projectiles use, so weak-point `override_damage` still applies. Each owner is hit
## once however many of its hitboxes the blast overlaps. It is NOT a blast in the
## `is_blast` sense, so blast-only ("green") targets shrug it off.
##
## The blast radius is set from `blast_radius` on ready (the scene's sphere shape is
## just a placeholder), so tune it here in the Inspector.
##
## Looks are child nodes, tuned on the nodes themselves: `TrailGlow` / `TrailCore`
## (Trail3D, the wide red and thin hot ribbons behind the orb), `Burst` (motes) and
## `Streaks` (StreakBurst, sparks thrown from the blast). Any of the trails or
## Streaks can be deleted. Extra Trail3D children are picked up automatically.

## Seconds after the toss before it detonates.
@export_range(0.1, 10.0, 0.05) var fuse_time: float = 1.5
## Damage dealt to each enemy caught in the blast.
@export_range(0, 20, 1) var damage: int = 1
## Radius of the detonation sphere (world units).
@export_range(0.25, 10.0, 0.25) var blast_radius: float = 2.0
## Only damage members of the `enemy` group. Off = breakables and other
## destructibles with a HitBox are caught too.
@export var enemies_only: bool = true
## Also detonate early the moment the orb touches an enemy's HitBox.
@export var detonate_on_contact: bool = false
## Random tumble applied on launch (radians/sec).
@export var spin: float = 6.0

@export_group("Debug")
## Briefly draw the blast sphere on detonation, to see what the radius covers.
@export var show_radius_flash: bool = true
@export_range(0.05, 1.0, 0.05) var radius_flash_time: float = 0.15
@export var debug_log: bool = false

@export_group("Sound")
## Played where it detonates. Empty = silent.
@export var detonate_sound: AudioStream = preload("res://assets/sounds/dunk.wav")
@export var detonate_volume_db: float = 0.0
@export_range(0.0, 0.5, 0.01) var detonate_pitch_variation: float = 0.1

var _launched: bool = false
var _detonated: bool = false
var _pending_impulse: Vector3 = Vector3.ZERO

@onready var _blast_area: Area3D = $BlastArea
@onready var _blast_shape: CollisionShape3D = $BlastArea/CollisionShape3D
@onready var _contact_area: Area3D = $ContactArea
@onready var _mesh: Node3D = $Mesh
@onready var _light: Light3D = get_node_or_null(^"Light") as Light3D
@onready var _burst: GPUParticles3D = $Burst
@onready var _streaks: StreakBurst = get_node_or_null(^"Streaks") as StreakBurst
@onready var _radius_flash: MeshInstance3D = $RadiusFlash


func _ready() -> void:
	# Own copy of the shape, so resizing one orb never resizes every other.
	var sphere := SphereShape3D.new()
	sphere.radius = blast_radius
	_blast_shape.shape = sphere
	_radius_flash.scale = Vector3.ONE * blast_radius
	_radius_flash.visible = false
	set_physics_process(detonate_on_contact)
	get_tree().create_timer(fuse_time, false).timeout.connect(detonate)
	if _pending_impulse != Vector3.ZERO:
		_apply_launch(_pending_impulse)


## Throw the orb. Safe to call before or after it enters the tree, like PowerDrop.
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


## Only runs with `detonate_on_contact`.
func _physics_process(_delta: float) -> void:
	for area in _contact_area.get_overlapping_areas():
		var hb := area as HitBox
		if hb and _is_valid_target(hb.get_receiver()):
			detonate()
			return


## Blow up now: damage everything in the radius, play the burst, then free once it
## has finished. Safe to call more than once.
func detonate() -> void:
	if _detonated or not is_inside_tree():
		return
	_detonated = true
	set_physics_process(false)
	var hits: int = _apply_damage()

	# Stop being a physical object but stay alive long enough for the burst.
	set_deferred(&"freeze", true)
	collision_layer = 0
	collision_mask = 0
	_mesh.visible = false
	if _light:
		_light.visible = false
	var linger: float = maxf(_burst.lifetime, radius_flash_time if show_radius_flash else 0.0)
	# Stop drawing the toss trails; what's already drawn fades over their lifetime.
	for child in get_children():
		var trail := child as Trail3D
		if trail:
			trail.emitting = false
			linger = maxf(linger, trail.lifetime)
	_burst.restart()
	if _streaks:
		_streaks.play()
		linger = maxf(linger, _streaks.get_duration())
	Sfx.play_at(self, detonate_sound, global_position, detonate_volume_db, detonate_pitch_variation)
	if show_radius_flash:
		_radius_flash.visible = true
		get_tree().create_timer(radius_flash_time).timeout.connect(_hide_radius_flash)
	get_tree().create_timer(linger + 0.3).timeout.connect(queue_free)
	if debug_log:
		print("[ExplosiveOrb] Detonated at %s — %d hit(s)" % [str(global_position), hits])


func _hide_radius_flash() -> void:
	if is_instance_valid(_radius_flash):
		_radius_flash.visible = false


## Hit each valid owner inside the blast once. Overlaps are as of the last physics
## step, which is current: the area has been monitoring the whole flight.
func _apply_damage() -> int:
	var hit: Array[Node] = []
	for area in _blast_area.get_overlapping_areas():
		var hb := area as HitBox
		if hb == null:
			continue
		var receiver: Node = hb.get_receiver()
		if receiver in hit or not _is_valid_target(receiver):
			continue
		hit.append(receiver)
		hb.receive_hit(damage)
	return hit.size()


func _is_valid_target(receiver: Node) -> bool:
	if receiver == null or not is_instance_valid(receiver):
		return false
	if enemies_only and not receiver.is_in_group("enemy"):
		return false
	if receiver.has_method("is_defeated") and bool(receiver.call("is_defeated")):
		return false
	return true
