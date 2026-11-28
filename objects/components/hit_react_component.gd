extends Component
class_name HitReactComponent

## Flash + shake (and, later, a particle burst) reaction to taking damage —
## shared by enemies and the player.
##
##   - Flash: builds a ShaderMaterial from flash_shader and assigns it as a
##     material_overlay to every MeshInstance3D under mesh_root, then pulses
##     flash_modifier 1 -> 0 (the model's real materials show at rest).
##   - Shake: a decaying positional jitter on mesh_root. mesh_root is a visual
##     *child* (a mesh), so the offset composes with any body movement instead of
##     fighting it.
##   - extra_offset: an extra local offset the owner layers on each frame (e.g.
##     the player's brake bob), composed into the same single position write.
##
## Trigger: a Destructible host that emits `hit` is auto-connected in
## _setup (enemies need zero wiring); anything else just calls trigger().

## Overlay shader for the flash (defaults to the shared blink shader).
@export var flash_shader: Shader = preload("res://vfx/shaders/blink.gdshader")
## Flash colour.
@export var flash_color: Color = Color(1.0, 0.05, 0.1, 1.0)
## Seconds ONE flash takes to fade from full to none.
@export var flash_duration: float = 0.18
## Flashes per hit. 1 = a single blink; more makes a throb — back-to-back
## flashes, each fainter than the last. Total time = count × flash_duration.
@export_range(1, 8, 1) var flash_count: int = 1
## Peak of each flash after the first, relative to the one before it
## (0.55: full, 55%, 30%…). 1 = every flash equally bright.
@export_range(0.0, 1.0, 0.05) var flash_falloff: float = 0.55
## Peak positional jitter (world units), decays to 0.
@export var shake_strength: float = 0.12
## Seconds the shake decays over.
@export var shake_duration: float = 0.25
## Visual node to flash + shake. Empty = the first MeshInstance3D under the
## parent (e.g. an enemy's "Body").
@export var mesh_root_path: NodePath
## One-shot particle burst spawned on hit (optional).
@export var hit_burst: PackedScene
## One-shot particle burst spawned on death (optional). Plays from the parent's
## `died` signal for enemies, or a trigger_death() call for the player.
@export var death_burst: PackedScene

## Extra local offset layered onto mesh_root every frame. Owners that need it
## (e.g. the player's bob) set it; others leave it at zero.
var extra_offset: Vector3 = Vector3.ZERO

var _mesh_root: Node3D = null
var _mesh_rest: Vector3 = Vector3.ZERO
var _flash_material: ShaderMaterial = null
## Seconds since the current flash sequence started; < 0 = idle.
var _flash_elapsed: float = -1.0
# The sequence playing: one colour per pulse, each pulse's length, the falloff.
var _seq_colors: Array[Color] = []
var _seq_duration: float = 0.18
var _seq_falloff: float = 1.0
var _seq_pulse: int = -1
var _shake_timer: float = 0.0


func _setup() -> void:
	_resolve_mesh_root()
	_setup_flash()
	if host and host.has_signal("hit"):
		host.hit.connect(_on_parent_hit)
	if host and host.has_signal("died"):
		host.died.connect(_on_parent_died)


## Kick off a flash + shake and spawn the hit burst.
func trigger() -> void:
	var colors: Array[Color] = []
	for i in maxi(flash_count, 1):
		colors.append(flash_color)
	flash(colors, flash_duration, flash_falloff)
	_shake_timer = shake_duration
	_spawn_burst(hit_burst)


## Spawn the death burst. Auto-called from the parent's `died` signal (enemies);
## the player (no such signal) calls this directly.
func trigger_death() -> void:
	_spawn_burst(death_burst)


## Play a flash sequence on its own — no shake, no burst. One pulse per colour,
## each `duration` long, each peak `falloff` × the one before. Replaces whatever
## sequence is playing. For non-damage feedback (a heal) on the same overlay.
func flash(colors: Array[Color], duration: float, falloff: float = 1.0) -> void:
	if colors.is_empty() or _flash_material == null:
		return
	_seq_colors = colors.duplicate()
	_seq_duration = maxf(duration, 0.001)
	_seq_falloff = falloff
	_seq_pulse = -1
	_flash_elapsed = 0.0


func _on_parent_hit(_amount: int) -> void:
	trigger()


func _on_parent_died() -> void:
	trigger_death()


func _physics_process(delta: float) -> void:
	if _flash_material and _flash_elapsed >= 0.0:
		var pulse: int = int(_flash_elapsed / _seq_duration)
		if pulse != _seq_pulse and pulse < _seq_colors.size():
			_seq_pulse = pulse
			_flash_material.set_shader_parameter("flash_color", _seq_colors[pulse])
		_flash_material.set_shader_parameter("flash_modifier", _flash_strength(_flash_elapsed))
		_flash_elapsed += delta
		if _flash_elapsed >= _seq_duration * _seq_colors.size():
			_flash_elapsed = -1.0
			_flash_material.set_shader_parameter("flash_modifier", 0.0)

	if not _mesh_root:
		return
	var shake := Vector3.ZERO
	if _shake_timer > 0.0:
		_shake_timer = maxf(_shake_timer - delta, 0.0)
		var decay := _shake_timer / maxf(shake_duration, 0.001)
		shake = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * shake_strength * decay
	_mesh_root.position = _mesh_rest + extra_offset + shake


## Flash intensity `t` seconds into the sequence: pulse i snaps on at
## falloff^i and fades linearly to 0 over its duration.
func _flash_strength(t: float) -> float:
	var pulse: int = int(t / _seq_duration)
	if pulse >= _seq_colors.size():
		return 0.0
	var within: float = (t - pulse * _seq_duration) / _seq_duration
	return pow(_seq_falloff, pulse) * (1.0 - within)


func _resolve_mesh_root() -> void:
	if mesh_root_path != NodePath() and has_node(mesh_root_path):
		_mesh_root = get_node(mesh_root_path) as Node3D
	if not _mesh_root:
		_mesh_root = _find_first_mesh(host)
	if _mesh_root:
		_mesh_rest = _mesh_root.position


## First MeshInstance3D under `node` (direct children first, then depth-first).
func _find_first_mesh(node: Node) -> Node3D:
	if node == null:
		return null
	for child in node.get_children():
		if child is MeshInstance3D:
			return child as MeshInstance3D
	for child in node.get_children():
		var found: Node3D = _find_first_mesh(child)
		if found:
			return found
	return null


func _setup_flash() -> void:
	if not flash_shader or not _mesh_root:
		return
	_flash_material = ShaderMaterial.new()
	_flash_material.shader = flash_shader
	_flash_material.set_shader_parameter("flash_color", flash_color)
	_flash_material.set_shader_parameter("flash_modifier", 0.0)
	_assign_overlay_recursive(_mesh_root)


## Assign the shared overlay to every MeshInstance3D in the subtree, so the whole
## visual flashes off one material.
func _assign_overlay_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = _flash_material
	for child in node.get_children():
		_assign_overlay_recursive(child)


## Spawn a one-shot particle burst at the visual's position, detached into the
## scene root so it outlives the entity (enemies free shortly after death). The
## burst frees itself once its longest emitter finishes.
func _spawn_burst(scene: PackedScene) -> void:
	if not scene:
		return
	var tree: SceneTree = get_tree()
	if not tree or not tree.current_scene:
		return
	var inst: Node = scene.instantiate()
	tree.current_scene.add_child(inst)
	var anchor: Node3D = _mesh_root if _mesh_root else host as Node3D
	if inst is Node3D and anchor:
		(inst as Node3D).global_position = anchor.global_position
	_play_burst_oneshot(inst)


## Fire every GPUParticles3D in the burst one-shot, then free it after the longest
## emitter's lifetime.
func _play_burst_oneshot(root: Node) -> void:
	var emitters: Array[GPUParticles3D] = []
	_collect_particles(root, emitters)
	var max_life: float = 0.0
	for p in emitters:
		p.one_shot = true
		p.restart()
		max_life = maxf(max_life, p.lifetime)
	root.get_tree().create_timer(max_life + 0.3).timeout.connect(root.queue_free)


func _collect_particles(node: Node, out: Array[GPUParticles3D]) -> void:
	for child in node.get_children():
		if child is GPUParticles3D:
			out.append(child as GPUParticles3D)
		_collect_particles(child, out)
