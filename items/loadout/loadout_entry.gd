class_name LoadoutEntry
extends Resource
## One line of a Loadout's bag: an item and how many.

@export var item: ItemData
@export var weapon_id: StringName
@export_range(1, 999) var count: int = 1


func resolve_item() -> ItemData:
	if weapon_id != &"":
		return WeaponCatalog.find(weapon_id)
	return WeaponCatalog.resolve_item(item)


func assign_item(value: ItemData) -> void:
	if value is WeaponData:
		weapon_id = value.id
		item = null
	else:
		weapon_id = &""
		item = value
