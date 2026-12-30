extends EnemyAction
class_name HoldPostAction

## Stand still, facing the player, for `duration` seconds.
##
## Nest it under an attack to space that attack out: the brain picks top-level
## actions at random, but a child always runs straight after its parent.

@export var duration: float = 1.5


func run(token: int) -> bool:
	return await wait(duration, token)
