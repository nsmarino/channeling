extends Node3D
class_name SpinSlashVFX

## The Spin Slash's effect, in three layers, spawned at the player's feet:
##
##   1. Shockwave — the `Shockwave` GPUParticles3D: one flat quad (light_01_a)
##      that grows from the centre to the hit radius and fades. Tune its look on
##      the node; its final size follows the ability's radius × `shockwave_scale`,
##      and its height is the node's own position in this scene (it draws over
##      terrain, so it never clips).
##   2. Motes — the `Motes` GPUParticles3D: small sparks thrown out. Tune on the node.
##   3. Slashes — built here in code: `slash_count` slash_03_a quads placed round a
##      circle, each appearing a beat after the last so the ring is drawn in the
##      direction of the spin, over the spin's duration.
##
## play() is called by SpinSlashAbility right after spawning; the node frees
## itself once every layer has finished.

@export_group("Shockwave")
## Final shockwave diameter as a multiple of the hit diameter (1 = the edge of the
## shockwave is exactly the hit range).
@export_range(0.1, 3.0, 0.05) var shockwave_scale: float = 1.0

@export_group("Slashes")
@export var slash_texture: Texture2D = preload("res://assets/brackeys-vfx/particles/alpha/slash_03_a.png")
## Slashes in the ring.
@export_range(1, 24, 1) var slash_count: int = 6
## Distance from the player's centre.
@export_range(0.0, 6.0, 0.05) var slash_radius: float = 1.3
## Height of the ring above the feet.
@export_range(0.0, 3.0, 0.05) var slash_height: float = 0.9
## Size of each slash quad (world units).
@export var slash_size: Vector2 = Vector2(1.8, 1.8)
## 0 = upright, facing out from the player; 90 = lying flat. In between leans it.
@export_range(0.0, 90.0, 1.0) var slash_tilt_degrees: float = 70.0
## Seconds each slash takes to grow and fade.
@export_range(0.05, 2.0, 0.01) var slash_lifetime: float = 0.22
## Scale a slash pops in at, growing to 1.
@export_range(0.0, 2.0, 0.05) var slash_start_scale: float = 0.6
## Share of the spin over which the slashes are staggered (1 = the last slash
## appears as the spin ends, 0 = all at once).
@export_range(0.0, 1.0, 0.05) var slash_stagger: float = 0.85
@export var slash_color: Color = Color(1.0, 0.95, 0.85, 1.0)

@onready var _shockwave: GPUParticles3D = get_node_or_null(^"Shockwave") as GPUParticles3D
@onready var _motes: GPUParticles3D = get_node_or_null(^"Motes") as GPUParticles3D


## Fire all three layers. `start_yaw` is the facing the spin starts from (the
## first slash is in front), `spin_sign` +1 counter-clockwise / -1 clockwise.
func play(duration: float, hit_radius: float, start_yaw: float, spin_sign: float) -> void:
	var longest: float = 0.0
	if _shockwave:
		var mat := _shockwave.process_material as ParticleProcessMaterial
		if mat:
			# Own copy, so sizing this one never resizes another in flight.
			mat = mat.duplicate() as ParticleProcessMaterial
			var diameter: float = hit_radius * 2.0 * shockwave_scale
			mat.scale_min = diameter
			mat.scale_max = diameter
			_shockwave.process_material = mat
		_shockwave.restart()
		longest = maxf(longest, _shockwave.lifetime)
	if _motes:
		_motes.restart()
		longest = maxf(longest, _motes.lifetime)

	var step: float = 0.0
	if slash_count > 1:
		step = duration * slash_stagger / float(slash_count - 1)
	for i in slash_count:
		var angle: float = start_yaw + spin_sign * TAU * float(i) / float(slash_count)
		_spawn_slash(angle, spin_sign, step * i)
	longest = maxf(longest, step * maxi(slash_count - 1, 0) + slash_lifetime)

	get_tree().create_timer(longest + 0.2).timeout.connect(queue_free)


func _spawn_slash(angle: float, spin_sign: float, delay: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = slash_texture
	mat.albedo_color = Color(slash_color, 0.0)

	var quad := QuadMesh.new()
	quad.size = slash_size

	var slash := MeshInstance3D.new()
	slash.mesh = quad
	slash.material_override = mat
	slash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(slash)

	# -Z-forward convention: angle 0 is straight ahead of the player.
	var outward := Vector3(-sin(angle), 0.0, -cos(angle))
	# Points along the spin's travel, so the arc sweeps the right way.
	var tangent: Vector3 = Vector3.UP.cross(outward) * spin_sign
	var upright := Basis(tangent, Vector3.UP, outward)
	var tilted := Basis(tangent.normalized(), deg_to_rad(slash_tilt_degrees)) * upright
	slash.transform = Transform3D(tilted, outward * slash_radius + Vector3.UP * slash_height)
	slash.scale = Vector3.ONE * slash_start_scale

	# Hidden (alpha 0) through its delay, then pops in at full alpha, grows and fades.
	var tween: Tween = create_tween()
	if delay > 0.0:
		tween.tween_interval(delay)
	tween.tween_property(slash, "scale", Vector3.ONE, slash_lifetime) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(mat, "albedo_color:a", 0.0, slash_lifetime) \
			.from(slash_color.a).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
