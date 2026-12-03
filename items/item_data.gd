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
## 3D model shown when the item lies in the world (ItemPickup). Weapons leave
## this empty and use [member WeaponData.model_scene]. Null = a placeholder.
@export var model: PackedScene
## Taken on touch by a creature that already carries some of it. For currency
## and stackable consumables; gear always needs the interact button.
@export var auto_pickup: bool = false
@export var abilities: Array[ItemAbility] = []
