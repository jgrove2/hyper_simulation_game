class_name LoadoutEntry
extends Resource
## One line of a Loadout's bag: an item and how many.

@export var item: ItemData
@export_range(1, 999) var count: int = 1
