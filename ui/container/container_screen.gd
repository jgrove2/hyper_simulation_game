class_name ContainerScreen
extends CanvasLayer
## The looting menu: the player's bag on the left, a container's bag on the
## right (a corpse today, a chest later), both as grids of the inventory's
## own InventoryCells.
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

## Blocked while this is open. Optional.
@export var pause_menu: PauseMenu

var owner_creature: Node3D
## The player's bag.
var inventory: InventoryComponent
## The container being looted, and its bag.
var lootable: LootableComponent
var container: InventoryComponent
## Cells by index, per side.
var player_cells: Array[InventoryCell] = []
var container_cells: Array[InventoryCell] = []
var selected: InventoryCell

var _pause_was_allowed: bool = true
var _loot: LootComponent

@onready var player_grid: GridContainer = %PlayerGrid
@onready var container_grid: GridContainer = %ContainerGrid
@onready var container_title: Label = %ContainerTitle
@onready var weight_label: Label = %WeightLabel
@onready var name_label: Label = %NameLabel
@onready var description_label: Label = %DescriptionLabel
@onready var take_all_button: Button = %TakeAllButton
@onready var empty_label: Label = %EmptyLabel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	take_all_button.pressed.connect(take_all)
	refresh()


## The player: their InventoryComponent is the left grid, and their
## LootComponent's requests open this screen.
func bind(creature: Node3D) -> void:
	if _loot != null and _loot.loot_requested.is_connected(_on_loot_requested):
		_loot.loot_requested.disconnect(_on_loot_requested)
	_watch(inventory, false)
	owner_creature = creature
	inventory = (
		creature.get_node_or_null(^"InventoryComponent") as InventoryComponent
		if creature != null
		else null
	)
	_loot = (
		creature.get_node_or_null(^"LootComponent") as LootComponent if creature != null else null
	)
	if _loot != null:
		_loot.loot_requested.connect(_on_loot_requested)
	_watch(inventory, true)
	refresh()


func is_open() -> bool:
	return visible


## Shows [param target]'s bag next to the player's. Returns whether it opened.
func open_container(target: LootableComponent) -> bool:
	if is_open() or inventory == null or target == null or not target.is_lootable():
		return false
	if get_tree().paused:
		return false
	if pause_menu != null and (pause_menu.is_open() or not pause_menu.can_pause):
		return false
	var health := (
		owner_creature.get_node_or_null(^"HealthComponent") as HealthComponent
		if owner_creature != null
		else null
	)
	if health != null and health.is_dead():
		return false
	lootable = target
	container = target.inventory
	_watch(container, true)
	if pause_menu != null:
		_pause_was_allowed = pause_menu.can_pause
		pause_menu.can_pause = false
	selected = null
	refresh()
	show()
	get_tree().paused = true
	lootable.notify_opened()
	var first := _first_filled(container_cells)
	if first == null and not player_cells.is_empty():
		first = player_cells[0]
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
	get_tree().paused = false
	if pause_menu != null:
		pause_menu.can_pause = _pause_was_allowed
	if _loot != null:
		# The key that closed it must be let go before interact counts again.
		_loot.cancel()
	if is_instance_valid(was):
		was.notify_closed()
	closed.emit()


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


# --- Moving items --------------------------------------------------------------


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


# --- What InventoryCell asks its screen ----------------------------------------


func select_cell(cell: InventoryCell) -> void:
	if selected != null and is_instance_valid(selected):
		selected.set_selected(false)
	selected = cell
	if selected != null:
		selected.set_selected(true)
	_refresh_details()


## Double-click / Enter: to the other side.
func activate_cell(cell: InventoryCell) -> void:
	select_cell(cell)
	send_to_other_side(cell)


func get_cell_item(cell: InventoryCell) -> ItemData:
	if cell == null or cell.source == null:
		return null
	var stack := cell.source.get_slot(cell.index)
	return stack.item if stack != null else null


func can_drop(data: Variant, target: InventoryCell) -> bool:
	if not InventoryScreen.is_payload(data) or target == null or not is_open():
		return false
	var from: Variant = (data as Dictionary).get("source")
	if not _is_shown(from) or not _is_shown(target.source):
		return false
	return (from as InventoryComponent).get_slot(data.index) != null


func handle_drop(data: Variant, target: InventoryCell) -> bool:
	if not can_drop(data, target):
		return false
	var ok := ItemTransfer.move(data.source, data.index, target.source, target.index)
	select_cell(target)
	return ok


## Cell [param index] of the player's side.
func get_player_cell(index: int) -> InventoryCell:
	return player_cells[index] if index >= 0 and index < player_cells.size() else null


## Cell [param index] of the container's side.
func get_container_cell(index: int) -> InventoryCell:
	return container_cells[index] if index >= 0 and index < container_cells.size() else null


# --- Drawing -------------------------------------------------------------------


func refresh() -> void:
	if not is_node_ready():
		return
	_sync_cells(player_cells, player_grid, inventory)
	_sync_cells(container_cells, container_grid, container)
	_fill(player_cells, inventory)
	_fill(container_cells, container)
	if inventory != null:
		weight_label.text = (
			"Weight %.1f / %.1f%s"
			% [
				inventory.get_total_weight(),
				inventory.carry_capacity,
				"  (overloaded)" if inventory.is_overloaded() else ""
			]
		)
	else:
		weight_label.text = ""
	container_title.text = lootable.get_display_name() if lootable != null else ""
	var empty := container == null or container.is_empty()
	empty_label.visible = empty and container != null
	take_all_button.disabled = empty
	if selected != null and not is_instance_valid(selected):
		selected = null
	_refresh_details()


func _sync_cells(cells: Array[InventoryCell], grid: GridContainer, bag: InventoryComponent) -> void:
	var wanted := bag.get_slot_count() if bag != null else 0
	while cells.size() < wanted:
		var cell := InventoryCell.new()
		cell.kind = InventoryCell.Kind.BAG
		cell.index = cells.size()
		cell.screen = self
		cell.name = "Cell%d" % cell.index
		grid.add_child(cell)
		cells.append(cell)
	while cells.size() > wanted:
		var cell: InventoryCell = cells.pop_back()
		if selected == cell:
			selected = null
		cell.queue_free()
	for cell in cells:
		cell.source = bag


func _fill(cells: Array[InventoryCell], bag: InventoryComponent) -> void:
	for i in cells.size():
		var stack := bag.get_slot(i) if bag != null else null
		cells[i].show_item(
			stack.item if stack != null else null, stack.count if stack != null else 0
		)


func _refresh_details() -> void:
	if not is_node_ready():
		return
	var item: ItemData = (
		get_cell_item(selected) if selected != null and is_instance_valid(selected) else null
	)
	if item == null:
		name_label.text = ""
		description_label.text = (
			"Drag items between the bags. Double-click sends one to the other side."
		)
		return
	name_label.text = item.display_name
	var lines: Array[String] = []
	if item.description != "":
		lines.append(item.description)
	if item is EquipmentData:
		lines.append(
			(
				"%s, armor %.0f"
				% [
					EquipmentComponent.slot_name((item as EquipmentData).slot),
					(item as EquipmentData).armor
				]
			)
		)
	elif item is WeaponData:
		lines.append("Weapon, damage %.0f" % (item as WeaponData).base_damage)
	lines.append("Weight %.1f" % item.weight)
	description_label.text = "\n".join(lines)


func _first_filled(cells: Array[InventoryCell]) -> InventoryCell:
	for cell in cells:
		if get_cell_item(cell) != null:
			return cell
	return cells[0] if not cells.is_empty() else null


func _is_shown(bag: Variant) -> bool:
	return bag != null and (bag == inventory or bag == container)


func _watch(bag: InventoryComponent, on: bool) -> void:
	if bag == null:
		return
	if on and not bag.changed.is_connected(refresh):
		bag.changed.connect(refresh)
	elif not on and bag.changed.is_connected(refresh):
		bag.changed.disconnect(refresh)


func _on_loot_requested(target: LootableComponent) -> void:
	open_container(target)
