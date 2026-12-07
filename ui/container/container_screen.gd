class_name ContainerScreen
extends ItemScreen
## The looting menu: the player's bag on the left, a container's bag on the
## right (a corpse or world prop), both as BagGrids of InventoryCells.
## It works with any LootableComponent and knows nothing of what holds it.
##
## Drag and drop moves items: within a bag (move, merge or swap, like the
## inventory screen) and between the two ([ItemTransfer]). Double-click or
## Enter sends a stack to the other side; Take All empties the container
## into the bag. Click selects and shows the item's details.
##
## Opens through [method open_container] (the player's LootComponent asks
## for it: [method bind] connects that). Like the InventoryScreen it pauses
## the scene tree and keeps the pause menu shut while open, and won't open
## over another menu or for a dead owner. Esc, the inventory key and
## interact close it.

signal opened(lootable: LootableComponent)
signal closed

## The player's bag.
var inventory: InventoryComponent
## The container being looted, and its bag.
var lootable: LootableComponent
var container: InventoryComponent
## Cells by index, per side.
var player_cells: Array[InventoryCell]:
	get:
		return player_grid.cells
var container_cells: Array[InventoryCell]:
	get:
		return container_grid.cells

var _loot: LootComponent

@onready var player_grid: BagGrid = %PlayerGrid
@onready var container_grid: BagGrid = %ContainerGrid
@onready var container_title: Label = %ContainerTitle
@onready var weight_label: Label = %WeightLabel
@onready var take_all_button: Button = %TakeAllButton
@onready var empty_label: Label = %EmptyLabel


func _ready() -> void:
	super()
	player_grid.cell_created.connect(_connect_cell)
	container_grid.cell_created.connect(_connect_cell)
	take_all_button.pressed.connect(take_all)
	refresh()


## Before the other menus see the key: the inventory screen would otherwise
## take the inventory key and the pause menu Esc.
func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if (
		event.is_action_pressed(&"pause")
		or event.is_action_pressed(&"ui_cancel")
		or event.is_action_pressed(&"inventory")
		or event.is_action_pressed(&"interact")
	):
		get_viewport().set_input_as_handled()
		close()


## The player: their InventoryComponent is the left grid, and their
## LootComponent's requests open this screen.
func bind(creature: Node3D) -> void:
	if _loot != null and _loot.loot_requested.is_connected(open_container):
		_loot.loot_requested.disconnect(open_container)
	_watch(inventory, false)
	owner_creature = creature
	inventory = null
	_loot = null
	if creature != null:
		inventory = creature.get_node_or_null(^"InventoryComponent") as InventoryComponent
		_loot = creature.get_node_or_null(^"LootComponent") as LootComponent
	if _loot != null:
		_loot.loot_requested.connect(open_container)
	_watch(inventory, true)
	refresh()


## Shows [param target]'s bag next to the player's. Returns whether it opened.
func open_container(target: LootableComponent) -> bool:
	if is_open() or inventory == null or target == null or not target.is_lootable():
		return false
	if get_tree().paused or _is_blocked():
		return false
	lootable = target
	container = target.inventory
	_watch(container, true)
	selected = null
	_pause_game()
	refresh()
	show()
	lootable.notify_opened()
	var first := container_grid.get_first_filled()
	if first == null:
		first = player_grid.get_cell(0)
	if first != null:
		select_cell(first)
		first.grab_focus.call_deferred()
	opened.emit(lootable)
	return true


func close() -> void:
	if not is_open():
		return
	hide()
	_watch(container, false)
	var was := lootable
	lootable = null
	container = null
	selected = null
	refresh()
	_resume_game()
	if _loot != null:
		# The key that closed it must be let go before interact counts again.
		_loot.cancel()
	if is_instance_valid(was):
		was.notify_closed()
	closed.emit()


## Moves everything in the container into the player's bag.
func take_all() -> int:
	if not is_open():
		return 0
	return ItemTransfer.move_all(container, inventory)


## Sends the stack in [param cell] to the other bag.
func send_to_other_side(cell: InventoryCell) -> bool:
	if cell == null or not is_open():
		return false
	var to := container if cell.source == inventory else inventory
	return ItemTransfer.quick_move(cell.source, cell.index, to)


## Double-click / Enter: to the other side.
func activate_cell(cell: InventoryCell) -> void:
	select_cell(cell)
	send_to_other_side(cell)


func can_drop(data: Variant, target: InventoryCell) -> bool:
	if not data is InventoryDragData or target == null or not is_open():
		return false
	var drag := data as InventoryDragData
	if not _is_shown(drag.source) or not _is_shown(target.source):
		return false
	return ItemTransfer.can_move(drag.source, drag.index, target.source, target.index)


func handle_drop(data: Variant, target: InventoryCell) -> bool:
	if not can_drop(data, target):
		return false
	var drag := data as InventoryDragData
	var ok := ItemTransfer.move(drag.source, drag.index, target.source, target.index)
	select_cell(target)
	return ok


## Cell [param index] of the player's side.
func get_player_cell(index: int) -> InventoryCell:
	return player_grid.get_cell(index)


## Cell [param index] of the container's side.
func get_container_cell(index: int) -> InventoryCell:
	return container_grid.get_cell(index)


func refresh() -> void:
	if not is_node_ready():
		return
	player_grid.bag = inventory
	container_grid.columns = maxi(container.grid_columns, 1) if container != null else 8
	container_grid.bag = container
	weight_label.text = _weight_text(inventory, "overloaded")
	container_title.text = lootable.get_display_name() if lootable != null else ""
	var empty := container == null or container.is_empty()
	empty_label.visible = empty and container != null and not container.fixed_size
	take_all_button.disabled = empty
	if not is_instance_valid(selected):
		selected = null
	_refresh_details()


func _get_hint() -> String:
	if container != null and container.weapons_only:
		return "Weapons only. Drag or double-click to move items."
	return "Drag items between the bags. Double-click sends one to the other side."


func _is_shown(bag: InventoryComponent) -> bool:
	return bag != null and (bag == inventory or bag == container)


func _watch(bag: InventoryComponent, on: bool) -> void:
	if bag == null:
		return
	if on and not bag.changed.is_connected(refresh):
		bag.changed.connect(refresh)
	elif not on and bag.changed.is_connected(refresh):
		bag.changed.disconnect(refresh)
