class_name BagGrid
extends GridContainer
## A grid of InventoryCells showing one InventoryComponent, one cell per bag
## cell. It adds and removes cells as the bag grows and fills them with the
## bag's stacks on [method refresh]. The screen that owns it wires each new
## cell up through [signal cell_created].

signal cell_created(cell: InventoryCell)

## The bag shown. Null = no cells.
var bag: InventoryComponent:
	set(value):
		bag = value
		refresh()

var cells: Array[InventoryCell] = []


## Matches the cells to the bag and shows its stacks.
func refresh() -> void:
	var wanted := bag.get_slot_count() if bag != null else 0
	while cells.size() < wanted:
		var cell := InventoryCell.new()
		cell.kind = InventoryCell.Kind.BAG
		cell.index = cells.size()
		cell.name = "Cell%d" % cell.index
		add_child(cell)
		cells.append(cell)
		cell_created.emit(cell)
	while cells.size() > wanted:
		cells.pop_back().queue_free()
	for cell in cells:
		cell.source = bag
		var stack := bag.get_slot(cell.index)
		cell.show_item(stack.item if stack != null else null, stack.count if stack != null else 0)


## Cell [param index], or null.
func get_cell(index: int) -> InventoryCell:
	return cells[index] if index >= 0 and index < cells.size() else null


## The first cell holding an item, else the first cell, else null.
func get_first_filled() -> InventoryCell:
	for cell in cells:
		if cell.item != null:
			return cell
	return get_cell(0)
