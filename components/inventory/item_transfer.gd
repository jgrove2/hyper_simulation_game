class_name ItemTransfer
extends RefCounted
## Moves stacks between the cells of two InventoryComponents: the player's
## bag and a container's (a corpse, later a chest). Within one inventory it is
## [method InventoryComponent.move_slot], so both work the same way: onto an
## empty cell the stack moves, onto the same stackable item it merges (what
## doesn't fit stays behind), onto anything else the two swap places.
## Nothing here holds state; the ContainerScreen calls it.


## Moves the stack in [param from] cell [param from_index] to [param to] cell
## [param to_index]. A [param to_index] outside the grid puts it wherever
## [method InventoryComponent.add_item] would. Returns success.
static func move(
	from: InventoryComponent, from_index: int, to: InventoryComponent, to_index: int
) -> bool:
	if from == null or to == null:
		return false
	if from == to:
		return from.move_slot(from_index, to_index)
	var moving := from.get_slot(from_index)
	if moving == null:
		return false
	if to_index < 0 or to_index >= to.get_slot_count():
		return quick_move(from, from_index, to)
	var item := moving.item
	var count := moving.count
	var target := to.get_slot(to_index)
	if target == null:
		from.remove_from_slot(from_index, count)
		to.add_item_at(to_index, item, count)
		return true
	if target.holds(item) and target.get_space() > 0:
		var put := mini(target.get_space(), count)
		from.remove_from_slot(from_index, put)
		to.add_item_at(to_index, item, put)
		return true
	# Anything else: the two stacks change places.
	var other_item := target.item
	var other_count := target.count
	from.remove_from_slot(from_index, count)
	to.remove_from_slot(to_index, other_count)
	to.add_item_at(to_index, item, count)
	from.add_item_at(from_index, other_item, other_count)
	return true


## Moves the whole stack in [param from] cell [param index] into [param to]
## wherever it fits (topping up stacks first). Returns success.
static func quick_move(from: InventoryComponent, index: int, to: InventoryComponent) -> bool:
	if from == null or to == null or from == to:
		return false
	var stack := from.get_slot(index)
	if stack == null:
		return false
	var item := stack.item
	var count := stack.count
	var added := to.add_item(item, count)
	if added <= 0:
		return false
	from.remove_from_slot(index, added)
	return true


## Moves everything in [param from] into [param to]. Returns how many items
## moved (counting every item in a stack).
static func move_all(from: InventoryComponent, to: InventoryComponent) -> int:
	if from == null or to == null or from == to:
		return 0
	var moved := 0
	for index in from.get_slot_count():
		var stack := from.get_slot(index)
		if stack == null:
			continue
		var count := stack.count
		if quick_move(from, index, to):
			moved += count
	return moved
