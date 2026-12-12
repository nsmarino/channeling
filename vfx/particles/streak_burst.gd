extends Node3D
class_name StreakBurst

## A handful of glowing streaks thrown out from this node, arcing down under
## gravity: one Trail3D per streak, moved along a simple ballistic path. Purely
## visual — no physics, no damage — so streaks pass through walls and floors.
##
## Add it to anything that goes bang and call play(). The streaks don't follow the
## node once thrown, but they are its children: keep it alive for get_duration()
## seconds, or tick `free_when_done` and let it free itself.

## Every streak has flown and faded.
signal finished

## Throw the streaks as soon as the node enters the tree, instead of on play().
@export var play_on_ready: bool = false
## Free this node once every streak has faded.
@export var free_when_done: bool = false

@export_group("Throw")
@export_range(1, 32, 1) var streak_count: int = 8
## Outward (horizontal) speed range (m/s).
@export_range(0.0, 30.0, 0.25) var speed_min: float = 4.0
@export_range(0.0, 30.0, 0.25) var speed_max: float = 7.0
## Upward speed range (m/s).
@export_range(-10.0, 30.0, 0.25) var upward_min: float = 2.5
@export_range(-10.0, 30.0, 0.25) var upward_max: float = 7.0
## Downward pull (m/s²).
@export_range(0.0, 60.0, 0.5) var gravity: float = 14.0
## How uneven the spacing round the circle is (0 = evenly spaced, 1 = ragged).
@export_range(0.0, 1.0, 0.05) var angle_jitter: float = 0.6

@export_group("Streak")
## Seconds each streak flies before it stops growing and fades.
@export_range(0.05, 3.0, 0.05) var flight_time: float = 0.4
## Seconds each point of the streak lasts. Longer = longer tails.
@export_range(0.05, 2.0, 0.01) var trail_lifetime: float = 0.22
## Widest point (world units).
@export_range(0.01, 1.0, 0.01) var width: float = 0.1
## Width along the streak (x = 0 at the head, 1 at the tail).
@export var width_curve: Curve
## Colour along the streak (0 = head, 1 = tail).
@export var color_gradient: Gradient
## Shorter = smoother curves, more vertices.
@export_range(0.02, 1.0, 0.01) var min_section_length: float = 0.06

var _trails: Array[Trail3D] = []
var _velocities: Array[Vector3] = []
var _elapsed: float = 0.0


func _ready() -> void:
	set_process(false)
	if play_on_ready:
		play()


## Seconds from play() until the last streak has faded.
func get_duration() -> float:
	return flight_time + trail_lifetime


## Throw a fresh set of streaks from where the node is now.
func play() -> void:
	_clear()
	_elapsed = 0.0
	var slice: float = TAU / float(streak_count)
	var start: float = randf() * TAU
	for i in streak_count:
		var angle: float = start + slice * (i + randf_range(-0.5, 0.5) * angle_jitter)
		var outward: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * randf_range(speed_min, speed_max)
		_velocities.append(outward + Vector3.UP * randf_range(upward_min, upward_max))
		_trails.append(_make_trail())
	set_process(true)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < flight_time:
		for i in _trails.size():
			_velocities[i] += Vector3.DOWN * gravity * delta
			_trails[i].global_position += _velocities[i] * delta
		return
	for trail in _trails:
		if trail.emitting:
			trail.emitting = false
	if _elapsed >= get_duration():
		_clear()
		set_process(false)
		finished.emit()
		if free_when_done:
			queue_free()


func _make_trail() -> Trail3D:
	var trail := Trail3D.new()
	# Detached from our transform, so a tumbling or moving owner can't drag it, and
	# placed before it enters the tree, so it starts drawing from here.
	trail.top_level = true
	trail.position = global_position
	trail.lifetime = trail_lifetime
	trail.width = width
	trail.width_curve = width_curve
	trail.color_gradient = color_gradient
	trail.min_section_length = min_section_length
	trail.material_mode = LineBase3D.MATERIAL_MODE_ADD
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trail)
	return trail


func _clear() -> void:
	for trail in _trails:
		trail.queue_free()
	_trails.clear()
	_velocities.clear()
