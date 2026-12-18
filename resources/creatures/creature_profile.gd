extends Resource
class_name CreatureProfile

## What a kind of creature IS, shared by every copy of it and, where a family of
## creatures has things in common (the Manicoppo variants), by several scenes.
## Assigned to an Enemy's `profile`. One `.tres` per creature in this folder.
##
## Deliberately small. Tuning that belongs to one node (HP, speeds, damage, clip
## names) stays on that node in the Inspector; add a field here only once two
## creatures genuinely share it — a sound set or the animation names, say — and
## never one that silently overrides a node's own export.

## The creature's name: log labels now, and any HUD that names what it's facing.
@export var display_name: String = ""
