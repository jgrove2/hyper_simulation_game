class_name ItemTransfer
extends RefCounted
## Moves stacks between the cells of two InventoryComponents: the player's
## bag and a container's (a corpse or world prop). Within one inventory it is
## [method InventoryComponent.move_slot], so both work the same way: onto an
## empty cell the stack moves, onto the same stackable item it merges (what
## doesn't fit stays behind), onto anything else the two swap places.
## Nothing here holds state; the ContainerScreen calls it.


## Validates a drop before either inventory changes. Both stacks must fit
## when swapping across bags.
static func can_move(
	from: InventoryComponent, from_index: int, to: InventoryComponent, to_index: int
) -> bool:
	if from == null or to == null or to_index < 0 or to_index >= to.get_slot_count():
		return false
	var moving := from.get_slot(from_index)
	if moving == null or not to.accepts_item(moving.item):
		return false
	if from == to:
		return from_index != to_index
	var target := to.get_slot(to_index)
	if target == null or _can_merge(moving, target, to):
		return true
	return (
		from.accepts_item(target.item)
		and (not from.weapons_only or target.count == 1)
		and (not to.weapons_only or moving.count == 1)
	)


## Moves, merges or swaps with one cell. An index outside the grid
## quick-moves into any available space.
static func move(
	from: InventoryComponent, from_index: int, to: InventoryComponent, to_index: int
) -> bool:
	if to == null:
		return false
	if to_index < 0 or to_index >= to.get_slot_count():
		return quick_move(from, from_index, to)
	if not can_move(from, from_index, to, to_index):
		return false
	if from == to:
		return from.move_slot(from_index, to_index)
	var moving := from.get_slot(from_index)
	var target := to.get_slot(to_index)
	if target == null or _can_merge(moving, target, to):
		var count := moving.count
		if target != null:
			count = mini(count, target.get_space())
		elif to.weapons_only:
			count = 1
		var added := to.add_item_at(to_index, moving.item, count)
		return from.remove_from_slot(from_index, added) > 0
	var item := moving.item
	var count := moving.count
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
	return _quick_move_count(from, index, to) > 0


static func _quick_move_count(from: InventoryComponent, index: int, to: InventoryComponent) -> int:
	if from == null or to == null or from == to:
		return 0
	var stack := from.get_slot(index)
	if stack == null:
		return 0
	var added := to.add_item(stack.item, stack.count)
	return from.remove_from_slot(index, added)


## Moves everything in [param from] into [param to]. Returns how many items
## moved (counting every item in a stack).
static func move_all(from: InventoryComponent, to: InventoryComponent) -> int:
	if from == null or to == null or from == to:
		return 0
	var moved := 0
	for index in from.get_slot_count():
		moved += _quick_move_count(from, index, to)
	return moved


static func _can_merge(moving: ItemStack, target: ItemStack, to: InventoryComponent) -> bool:
	return not to.weapons_only and target.holds(moving.item) and target.get_space() > 0
