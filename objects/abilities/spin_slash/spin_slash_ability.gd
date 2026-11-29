extends PlayerAbility
class_name SpinSlashAbility

## Slotted ability: plant your feet, spin the model a full turn and cut every
## enemy inside the `HitSphere` around you.
##
## Freezing is the body claim: begin_scripted_move() stops the player's movement,
## gravity and input, so for `spin_duration` the player stands exactly where they
## pressed. Only the Model turns (the body never rotates), and it's put back on the
## heading it started with, so the spin never changes where you were facing.
##
## The hit lands once, at `hit_time` through the spin, on each enemy whose HitBox
## overlaps `HitSphere` (one hit per enemy however many hitboxes it has). The
## sphere follows the player every frame, idle or not, so its overlaps are always
## current when the hit comes. Damage goes through HitBox.receive_hit(), like
## bumps, and each hit emits Events.attack_hit so the camera punch fires.
##
## Costs, cooldown and gating come from PlayerAbility, set in SpinSlash.tscn.

@export_group("Spin")
## Seconds the player is frozen and the model turns.
@export_range(0.05, 2.0, 0.01) var spin_duration: float = 0.35
## Full turns per use.
@export_range(1, 4, 1) var spin_turns: int = 1
## Off = counter-clockwise seen from above.
@export var clockwise: bool = false
## Shape of the turn over the spin (x = time 0-1, y = fraction turned 0-1).
## Empty = a fast start that eases out.
@export var spin_curve: Curve

@export_group("Damage")
## Damage dealt to each enemy in the sphere.
@export_range(0, 20, 1) var damage: int = 2
## Radius of the HitSphere (world units). Also sizes the shockwave.
@export_range(0.25, 10.0, 0.25) var radius: float = 2.5
## Height of the sphere's centre above the player's feet.
@export_range(0.0, 3.0, 0.05) var hit_height: float = 0.9
## When the hit lands, as a fraction of the spin (0 = the instant you press).
@export_range(0.0, 1.0, 0.05) var hit_time: float = 0.4
## Only damage members of the `enemy` group. Off = breakables too.
@export var enemies_only: bool = true
## Shove given to each enemy hit, away from the player. 0 = none.
@export_range(0.0, 40.0, 0.5) var enemy_knockback_force: float = 6.0
## Seconds the shove owns the enemy's movement.
@export_range(0.0, 2.0, 0.05) var enemy_knockback_duration: float = 0.3

@export_group("VFX")
## Played at the player's feet on use (SpinSlashVFX: shockwave, motes, slashes).
@export var vfx_scene: PackedScene = preload("res://objects/abilities/spin_slash/SpinSlashVFX.tscn")

@export_group("Sound")
## Played on the player on use. Empty = silent.
@export var sound: AudioStream = preload("res://assets/sounds/whoosh.wav")
@export_range(-40.0, 12.0, 0.5, "suffix:dB") var sound_volume_db: float = 0.0
@export_range(0.0, 0.5, 0.01) var sound_pitch_variation: float = 0.08

@export_group("Rig")
## Model spun during the slash, relative to the player's root.
@export var model_node: NodePath = ^"Model"
## The damage sphere, relative to this node.
@export var hit_area_node: NodePath = ^"HitSphere"

var _model: Node3D = null
var _hit_area: Area3D = null

var _spinning: bool = false
var _elapsed: float = 0.0
var _start_yaw: float = 0.0
var _hit_done: bool = false


func _setup() -> void:
	super._setup()
	_model = player_node(model_node) as Node3D
	_hit_area = get_node_or_null(hit_area_node) as Area3D
	if _hit_area:
		# Own shape sized from `radius`, so the Inspector value is the one used.
		var shape := _hit_area.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
		if shape:
			var sphere := SphereShape3D.new()
			sphere.radius = radius
			shape.shape = sphere
	else:
		push_warning("[SpinSlash] No HitSphere Area3D at '%s' — the slash can't hit anything." % hit_area_node)


func needs_body_claim() -> bool:
	return true


func is_busy() -> bool:
	return _spinning


func _tick(delta: float) -> void:
	# The ability node isn't spatial, so the sphere has no parent transform to
	# ride on: carry it with the player every frame.
	if _hit_area and body:
		_hit_area.global_position = body.global_position + Vector3.UP * hit_height
	if _spinning:
		_advance(delta)


func _activate() -> void:
	if not claim_body():
		return
	_spinning = true
	_elapsed = 0.0
	_hit_done = false
	_start_yaw = _model.rotation.y if _model else 0.0
	Sfx.play_on(body, sound, sound_volume_db, sound_pitch_variation)
	_spawn_vfx()
	if hit_time <= 0.0:
		_do_hit()


func _advance(delta: float) -> void:
	_elapsed += delta
	var t: float = clampf(_elapsed / maxf(spin_duration, 0.001), 0.0, 1.0)
	var turned: float = spin_curve.sample(t) if spin_curve else 1.0 - (1.0 - t) * (1.0 - t)
	if _model:
		_model.rotation.y = _start_yaw + _spin_sign() * TAU * spin_turns * turned
	if not _hit_done and t >= hit_time:
		_do_hit()
	if t >= 1.0:
		_finish()


func _finish() -> void:
	_spinning = false
	_restore_facing()
	release_body()


## Cut short (death, cutscene): put the model back and let the base release.
func on_deactivate() -> void:
	if _spinning:
		_spinning = false
		_restore_facing()
	super.on_deactivate()


func _restore_facing() -> void:
	if _model:
		_model.rotation.y = wrapf(_start_yaw, -PI, PI)


## +1 = counter-clockwise from above (rotation.y increasing).
func _spin_sign() -> float:
	return -1.0 if clockwise else 1.0


func _spawn_vfx() -> void:
	var world: Node = get_tree().current_scene
	if vfx_scene == null or world == null:
		return
	var vfx := vfx_scene.instantiate() as Node3D
	if vfx == null:
		return
	world.add_child(vfx)
	vfx.global_position = body.global_position
	if vfx.has_method("play"):
		vfx.call("play", spin_duration, radius, _start_yaw, _spin_sign())


## Hit each valid owner in the sphere once.
func _do_hit() -> void:
	_hit_done = true
	if _hit_area == null:
		return
	var hit: Array[Node] = []
	for area in _hit_area.get_overlapping_areas():
		var hb := area as HitBox
		if hb == null:
			continue
		var receiver: Node = hb.get_receiver()
		if receiver == null or receiver in hit or not _is_valid_target(receiver):
			continue
		hit.append(receiver)
		hb.receive_hit(damage)
		_shove(receiver)
		Events.attack_hit.emit(body, receiver, damage)
	if debug_log:
		print("[SpinSlash] %d hit(s)" % hit.size())


func _is_valid_target(receiver: Node) -> bool:
	if enemies_only and not receiver.is_in_group("enemy"):
		return false
	if receiver.has_method("is_defeated") and bool(receiver.call("is_defeated")):
		return false
	return true


## Pushed through the enemy's MovementComponent — it owns the enemy's velocity,
## so writing the body's directly would be overwritten the same frame.
func _shove(target: Node) -> void:
	if enemy_knockback_force <= 0.0 or not (target is Node3D):
		return
	var mc := target.get_node_or_null(^"MovementComponent")
	if mc == null or not mc.has_method("apply_knockback"):
		return
	var away: Vector3 = (target as Node3D).global_position - body.global_position
	away.y = 0.0
	if away.length_squared() < 0.0001:
		return
	mc.call("apply_knockback", away.normalized() * enemy_knockback_force, enemy_knockback_duration)
