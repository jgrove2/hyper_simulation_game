class_name WorldDropArea
extends ColorRect
## The dimmed backdrop around the inventory panel. Dragging an item out of
## the panel and letting go here drops it into the world.

var screen: InventoryScreen


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return screen != null and screen.can_drop_to_world(data)


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	screen.drop_payload_to_world(data)
