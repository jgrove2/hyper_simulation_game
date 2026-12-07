class_name Loadout
extends Resource
## What a creature starts with: worn and held items plus a bag. Pure data,
## shared by every creature that uses it; applying it never changes it.

## Worn and held, each in its own slot (a later item replaces an earlier one
## of the same slot, which goes to the bag).
@export var equipped: Array[ItemData] = []
## Carried in the bag.
@export var bag: Array[LoadoutEntry] = []
## Optional items rolled independently for each new inventory.
@export var loot_pool: Array[LootPoolEntry] = []
## Starts with the weapon in hand instead of holstered.
@export var start_drawn: bool = false


## Fills [param inventory] and puts the worn items on through
## [param equipment], the same way the player does it (bag, then equip).
func apply(inventory: InventoryComponent, equipment: EquipmentComponent) -> void:
	for item in equipped:
		if not EquipmentComponent.can_equip(item):
			push_warning("Loadout: %s can't be equipped" % (item.id if item != null else &"null"))
			continue
		inventory.add_item(item)
		equipment.equip(item)
	for entry in bag:
		if entry != null and entry.item != null:
			inventory.add_item(entry.item, entry.count)
	for entry in loot_pool:
		if entry != null and entry.item != null:
			inventory.add_item(entry.item, entry.roll_count())
	if start_drawn and equipment.wearer != null:
		var visual := (
			equipment.wearer.get_node_or_null(^"WeaponVisualComponent") as WeaponVisualComponent
		)
		if visual != null:
			visual.draw(false)
