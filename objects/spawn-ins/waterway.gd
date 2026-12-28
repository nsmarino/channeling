extends Node3D

## The restored waterway. FlagSpawner calls play_appear() when it spawns this
## during play; on a load it doesn't, and the water is simply there.
## Tune the flicker in the AnimationPlayer's `appear` clip.

@onready var _animation_player: AnimationPlayer = $AnimationPlayer


func play_appear() -> void:
	_animation_player.play(&"appear")
	# Apply the first key now, or the water shows whole for one frame.
	_animation_player.advance(0.0)
