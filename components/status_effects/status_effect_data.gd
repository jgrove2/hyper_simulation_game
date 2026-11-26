@abstract
class_name StatusEffectData
extends Resource
## Base Resource for a status effect's tuning (bleed now; poison, burn later).
##
## The Resource is shared and never changes at runtime. Each application
## creates a fresh StatusEffect instance via [method create_instance], so
## effects stack naturally: two bleeds are two instances ticking in parallel.

## Stable id used for resistances (e.g. &"bleed").
@export var id: StringName = &""
@export var display_name: String = ""


## Returns a new runtime instance scaled by [param potency] (1.0 = full,
## lowered by resistance).
@abstract func create_instance(potency: float) -> StatusEffect
