extends Resource
class_name FlagRule

## A derived GameManager flag: `result` is true exactly while every flag in
## `requires` is ("waterway_restored" = both waystones repaired).
##
## `result` is an ordinary flag to everything that reads it. Never set it by hand
## (given_flag, once_flag, EventStep): the rule would overwrite it. A rule may
## require another rule's result; don't make them circular.

## The flag this rule sets and clears. Only one rule per result.
@export var result: StringName = &""
## Every one of these must be set, in any order.
@export var requires: Array[StringName] = []
