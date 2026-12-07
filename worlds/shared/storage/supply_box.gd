extends StaticBody3D
## The Zoo supply box restocks when a new world instance is created.

const BREAD := preload("res://items/consumables/bread.tres")
const POTION := preload("res://items/consumables/health_potion.tres")


func _ready() -> void:
	var inventory: InventoryComponent = $InventoryComponent
	inventory.add_item(BREAD)
	inventory.add_item(POTION)
