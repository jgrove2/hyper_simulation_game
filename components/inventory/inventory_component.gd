class_name InventoryComponent
extends Node
## Stores item stacks in a grid for a creature or a world container.
##
## The bag is a grid of cells: each cell holds one ItemStack or nothing, and
## items stay in the cell they were put in (the inventory screen drags them
## around with [method move_slot]). It has [member grid_size] cells; when
## they are all full, growable bags add a row of [member grid_columns].
## Fixed grids keep their authored size and may accept only weapons.
##
## Carried weight (the bag plus whatever
## [member equipment] has on) can go past [member carry_capacity]; being
## over it slows stamina regeneration through [member stamina]. Stackable
## items fill existing stacks up to max_stack before starting a new one.

signal changed
signal item_added(item: ItemData, count: int)
signal item_removed(item: ItemData, count: int)
signal item_used(item: ItemData)
## Carried weight or the load it puts on stamina changed.
signal weight_changed(total: float, capacity: float)

## Weight the creature carries with no stamina penalty.
@export var carry_capacity: float = 30.0
## How much stamina regen drops per full capacity carried over the limit
## (0.5 = carrying double the capacity halves regen).
@export_range(0.0, 2.0, 0.01) var overload_regen_penalty: float = 0.5
## Stamina regen never drops below this share, however heavy the load.
@export_range(0.0, 1.0, 0.01) var min_regen_multiplier: float = 0.25
## Receives the weight penalty. Optional.
@export var stamina: StaminaComponent
## Worn and held items count toward the weight. Optional.
@export var equipment: EquipmentComponent
## Who eats and drinks the consumables (a Creature). Defaults to the parent.
@export var user: Node
## Cells the bag starts with (the inventory screen shows 8 x 5).
@export var grid_size: int = 40
## Cells per row; a full bag grows by one row.
@export var grid_columns: int = 8
## Keep the authored number of cells even when the grid fills.
@export var fixed_size: bool = false
## Accept physical weapons only. Each weapon occupies its own cell.
@export var weapons_only: bool = false

## One entry per cell: an ItemStack, or null for an empty cell.
var _slots: Array[ItemStack] = []


func _init() -> void:
	_slots.resize(grid_size)


func _ready() -> void:
	if fixed_size or _slots.size() < grid_size:
		_slots.resize(grid_size)
	if user == null:
		user = get_parent()
	if equipment != null:
		equipment.equipment_changed.connect(func(_s: int, _i: ItemData) -> void: _update_weight())
	_update_weight()


## Every stack in cell order, empty cells left out.
func get_stacks() -> Array[ItemStack]:
	var stacks: Array[ItemStack] = []
	for stack in _slots:
		if stack != null:
			stacks.append(stack)
	return stacks


func get_slot_count() -> int:
	return _slots.size()


## The stack in cell [param index], or null when it is empty.
func get_slot(index: int) -> ItemStack:
	if index < 0 or index >= _slots.size():
		return null
	return _slots[index]


func is_empty() -> bool:
	return get_stacks().is_empty()


func count_of(item: ItemData) -> int:
	var total := 0
	for stack in get_stacks():
		if stack.holds(item):
			total += stack.count
	return total


func has_item(item: ItemData, amount: int = 1) -> bool:
	return count_of(item) >= amount


## Whether a new stack of this item may be placed in this inventory.
func accepts_item(item: ItemData) -> bool:
	return item != null and (not weapons_only or (item is WeaponData and item.id != &"fists"))


## Fills existing stacks, then empty cells. Returns the amount that fit.
func add_item(item: ItemData, amount: int = 1) -> int:
	return add_item_at(-1, item, amount)


## Prefers [param index] before distributing the rest through the grid.
## Returns the amount that fit.
func add_item_at(index: int, item: ItemData, amount: int = 1) -> int:
	if not accepts_item(item) or amount <= 0:
		return 0
	var left := amount
	var target := get_slot(index)
	if index >= 0 and index < _slots.size():
		if target == null:
			left -= _place(index, item, left)
		elif not weapons_only and target.holds(item):
			var put := mini(target.get_space(), left)
			target.count += put
			left -= put
	left = _top_up(item, left)
	while left > 0:
		var empty_index := _first_empty()
		if empty_index < 0:
			break
		left -= _place(empty_index, item, left)
	var added := amount - left
	if added > 0:
		item_added.emit(item, added)
		_after_change()
	return added


## Moves the stack in cell [param from] to cell [param to]. Onto an empty
## cell it moves; onto the same stackable item it merges (what doesn't fit
## stays behind); onto anything else the two swap. Returns success.
func move_slot(from: int, to: int) -> bool:
	var moving := get_slot(from)
	if moving == null or to < 0 or to >= _slots.size() or from == to:
		return false
	var target := get_slot(to)
	if target == null:
		_slots[to] = moving
		_slots[from] = null
	elif not weapons_only and target.holds(moving.item) and target.get_space() > 0:
		var put := mini(target.get_space(), moving.count)
		target.count += put
		moving.count -= put
		if moving.count <= 0:
			_slots[from] = null
	else:
		_slots[to] = moving
		_slots[from] = target
	_after_change()
	return true


## Takes up to [param amount] from cell [param index]. Returns how many.
func remove_from_slot(index: int, amount: int = 1) -> int:
	var stack := get_slot(index)
	if stack == null or amount <= 0:
		return 0
	var take := mini(stack.count, amount)
	stack.count -= take
	if stack.count <= 0:
		_slots[index] = null
	item_removed.emit(stack.item, take)
	_after_change()
	return take


## Removes up to [param amount] of [param item], last cells first.
## Returns the amount removed.
func remove_item(item: ItemData, amount: int = 1) -> int:
	if item == null or amount <= 0:
		return 0
	var removed := 0
	for i in range(_slots.size() - 1, -1, -1):
		if removed >= amount:
			break
		var stack := _slots[i]
		if stack == null or not stack.holds(item):
			continue
		var take := mini(stack.count, amount - removed)
		stack.count -= take
		removed += take
		if stack.count <= 0:
			_slots[i] = null
	if removed > 0:
		item_removed.emit(item, removed)
		_after_change()
	return removed


## Uses one of [param item] if it is a consumable the inventory holds,
## taking it from the last cell that has it. Returns whether it was used up.
func use_item(item: ItemData) -> bool:
	for index in range(_slots.size() - 1, -1, -1):
		var stack := _slots[index]
		if stack != null and stack.holds(item):
			return use_slot(index)
	return false


## Uses one item from cell [param index] (consumables only).
func use_slot(index: int) -> bool:
	var stack := get_slot(index)
	if stack == null or not stack.item is ConsumableData:
		return false
	if not (stack.item as ConsumableData).consume(user):
		return false
	var item := stack.item
	remove_from_slot(index, 1)
	item_used.emit(item)
	return true


func clear() -> void:
	if is_empty():
		return
	for i in _slots.size():
		_slots[i] = null
	_after_change()


## Weight of the bag alone.
func get_bag_weight() -> float:
	var total := 0.0
	for stack in get_stacks():
		total += stack.get_weight()
	return total


## Everything carried: the bag plus worn and held items.
func get_total_weight() -> float:
	var total := get_bag_weight()
	if equipment != null:
		total += equipment.get_equipped_weight()
	return total


func is_overloaded() -> bool:
	return get_total_weight() > carry_capacity


## Stamina regen multiplier for the current load: 1 up to the capacity,
## then lower the further over it the creature is.
func get_regen_multiplier() -> float:
	if carry_capacity <= 0.0:
		return 1.0
	var over := maxf(get_total_weight() - carry_capacity, 0.0) / carry_capacity
	return maxf(1.0 - over * overload_regen_penalty, min_regen_multiplier)


## Fills existing stacks of [param item]; returns what is left over.
func _top_up(item: ItemData, amount: int) -> int:
	var left := amount
	if weapons_only or not item.stackable:
		return left
	for stack in _slots:
		if left <= 0:
			break
		if stack != null and stack.holds(item):
			var put := mini(stack.get_space(), left)
			stack.count += put
			left -= put
	return left


## Puts a new stack of up to [param amount] in empty cell [param index].
## Returns how many went in.
func _place(index: int, item: ItemData, amount: int) -> int:
	var size := 1
	if item.stackable and not weapons_only:
		size = mini(amount, maxi(item.max_stack, 1))
	_slots[index] = ItemStack.new(item, size)
	return size


## First empty cell; grows the grid by a row when there is none.
func _first_empty() -> int:
	var index := _slots.find(null)
	if index != -1 or fixed_size:
		return index
	index = _slots.size()
	_slots.resize(_slots.size() + maxi(grid_columns, 1))
	return index


func _after_change() -> void:
	changed.emit()
	_update_weight()


func _update_weight() -> void:
	if stamina != null:
		stamina.load_regen_multiplier = get_regen_multiplier()
	weight_changed.emit(get_total_weight(), carry_capacity)
