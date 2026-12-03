class_name InventoryDragData
extends RefCounted
## What an InventoryCell hands over when it is dragged: which cell the item
## comes from. The screen that receives the drop looks the item up itself.

var kind: InventoryCell.Kind
## Bag cell index, or the EquipmentComponent.Slot for equipment slots.
var index: int
## The bag the cell shows. Null for equipment slots.
var source: InventoryComponent


func _init(
	p_kind: InventoryCell.Kind = InventoryCell.Kind.BAG,
	p_index: int = 0,
	p_source: InventoryComponent = null
) -> void:
	kind = p_kind
	index = p_index
	source = p_source


func is_from_bag() -> bool:
	return kind == InventoryCell.Kind.BAG
