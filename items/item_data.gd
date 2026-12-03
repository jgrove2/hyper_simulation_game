class_name ItemData
extends Resource
## Base Resource for every item: weapons, shields, pelts, fangs, potions.
##
## Behaviour beyond plain stats lives in [member abilities]: a list of
## ItemAbility Resources. A new on-hit or on-use behaviour is a new ability
## added to the list, not a new item class.

@export var id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var icon: Texture2D
## Weight counts toward max carry weight and dodge distance.
@export var weight: float = 0.0
@export var stackable: bool = false
@export var max_stack: int = 1
## 3D model shown when the item lies in the world (ItemPickup) and rendered
## for its icon. Weapons and shields may leave it empty: they fall back to
## their held model (see [method get_world_model]). Null = a placeholder.
@export var model: PackedScene
## Taken on touch by a creature that already carries some of it. For currency
## and stackable consumables; gear always needs the interact button.
@export var auto_pickup: bool = false
@export var abilities: Array[ItemAbility] = []


## The scene that shows this item on the ground and in its icon, or null.
func get_world_model() -> PackedScene:
	return model


## The lines the inventory and loot menus show under the item's name:
## description, what kind of item it is, and its weight.
func get_details() -> String:
	var lines: Array[String] = []
	if not description.is_empty():
		lines.append(description)
	var summary := _get_summary()
	if not summary.is_empty():
		lines.append(summary)
	lines.append("Weight %.1f" % weight)
	return "\n".join(lines)


## One line on what the item does ("Weapon, damage 12"). Empty = none.
func _get_summary() -> String:
	return ""
