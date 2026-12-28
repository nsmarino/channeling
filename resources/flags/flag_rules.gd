extends Resource
class_name FlagRules

## The game's list of derived flags. There is one: flag_rules.tres, read by
## GameManager. Add a rule there, in the Inspector.

@export var rules: Array[FlagRule] = []
