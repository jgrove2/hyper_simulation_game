class_name ItemData
extends Resource
## Base Resource for every item: weapons, shields, pelts, fangs, potions.
##
## Behaviour beyond plain stats lives in [member abilities]: a list of
## ItemAbility Resources. Adding bleed to a sword means adding an
## ApplyStatusOnHitAbility to its list, not writing a new weapon class.

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
## Weight counts toward max carry weight and dodge distance.
@export var weight: float = 0.0
@export var stackable: bool = false
@export var max_stack: int = 1
@export var abilities: Array[ItemAbility] = []
