class_name ItemStack
extends RefCounted
## One inventory entry: an item and how many. Runtime state, so it never
## lives in the shared ItemData Resource.

var item: ItemData
var count: int = 1


func _init(p_item: ItemData = null, p_count: int = 1) -> void:
	item = p_item
	count = p_count


func get_weight() -> float:
	return item.weight * count if item != null else 0.0


## Room left on this stack for more of the same item.
func get_space() -> int:
	if item == null or not item.stackable:
		return 0
	return maxi(item.max_stack - count, 0)


## Whether [param other] counts as the same item (same Resource, or same id).
func holds(other: ItemData) -> bool:
	if item == null or other == null:
		return false
	return item == other or (item.id != &"" and item.id == other.id)
