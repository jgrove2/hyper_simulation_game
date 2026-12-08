class_name InventoryScreen
extends ItemScreen
## The inventory overlay, a fixed-size panel: equipment slots around a live
## preview of the player on the left, the bag as a grid of icon cells on the
## right, and the selected item's details with Use/Equip and Drop below.
##
## Toggled by the "inventory" action (I / gamepad Back); Esc also closes it.
## Opening pauses the scene tree and stops the pause menu from opening.
##
## Drag and drop: drag a bag cell onto another cell to move it (same
## stackable items merge, different items swap), onto an equipment slot to
## equip it, or off the panel to drop it into the world (the whole stack).
## Drag an equipment slot onto a bag cell to take it off there, or off the
## panel to drop it. Click selects; double-click or Enter uses or equips.
## Call [method bind] with the creature whose bag it shows.

signal opened
signal closed

## Spawned for dropped items.
@export var pickup_scene: PackedScene = preload("res://entities/pickups/item_pickup.tscn")
## Dropped items appear this far in front of the owner and this high, then
## are tossed forward and fall as physics objects.
@export var drop_distance: float = 0.5
@export var drop_height: float = 0.7
## Where dropped items go (the Game sets the current world). Null = next to
## the owner, under its parent.
@export var drop_parent: Node

var inventory: InventoryComponent
var equipment: EquipmentComponent
## Bag cells, by index.
var cells: Array[InventoryCell]:
	get:
		return grid.cells
## Equipment slot cells, by EquipmentComponent.Slot.
var slot_cells: Dictionary[EquipmentComponent.Slot, InventoryCell] = {}

@onready var grid: BagGrid = %Grid
@onready var weight_label: Label = %WeightLabel
@onready var use_button: Button = %UseButton
@onready var drop_button: Button = %DropButton
@onready var preview: PlayerPreview = %Preview
## The dimmed backdrop: letting go of a dragged item here drops it.
@onready var _world_drop_area: Control = $Dim


func _ready() -> void:
	super()
	grid.cell_created.connect(_connect_cell)
	_world_drop_area.set_drag_forwarding(
		Callable(),
		func(_at: Vector2, data: Variant) -> bool: return can_drop_to_world(data),
		func(_at: Vector2, data: Variant) -> void: drop_payload_to_world(data)
	)
	for slot: EquipmentComponent.Slot in EquipmentComponent.Slot.values():
		var cell := InventoryCell.new()
		cell.kind = InventoryCell.Kind.EQUIPMENT
		cell.index = slot
		cell.name = "Slot" + String(EquipmentComponent.Slot.keys()[slot]).to_pascal_case()
		slot_cells[slot] = cell
		_get_slot_parent(slot).add_child(cell)
		_connect_cell(cell)
	use_button.pressed.connect(use_selected)
	drop_button.pressed.connect(drop_selected)
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"inventory"):
		get_viewport().set_input_as_handled()
		toggle()
	elif is_open() and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		close()


## Shows [param creature]'s InventoryComponent and EquipmentComponent.
func bind(creature: Node3D) -> void:
	if inventory != null and inventory.changed.is_connected(refresh):
		inventory.changed.disconnect(refresh)
	if equipment != null and equipment.equipment_changed.is_connected(_on_equipment_changed):
		equipment.equipment_changed.disconnect(_on_equipment_changed)
	owner_creature = creature
	inventory = null
	equipment = null
	if creature != null:
		inventory = creature.get_node_or_null(^"InventoryComponent") as InventoryComponent
		equipment = creature.get_node_or_null(^"EquipmentComponent") as EquipmentComponent
	if inventory != null:
		inventory.changed.connect(refresh)
	if equipment != null:
		equipment.equipment_changed.connect(_on_equipment_changed)
	selected = null
	refresh()


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func open() -> void:
	if is_open() or inventory == null or _is_blocked():
		return
	_pause_game()
	refresh()
	show()
	if owner_creature is VoidCreature:
		preview.show_creature(owner_creature as VoidCreature)
	if not cells.is_empty():
		select_cell(cells[0])
		cells[0].grab_focus.call_deferred()
	opened.emit()


func close() -> void:
	if not is_open():
		return
	hide()
	preview.clear()
	_resume_game()
	closed.emit()


## Selects bag cell [param index].
func select_index(index: int) -> void:
	var cell := grid.get_cell(index)
	if cell != null:
		select_cell(cell)


## Double-click / Enter: use or equip a bag item, take off a worn one.
func activate_cell(cell: InventoryCell) -> void:
	if cell.locked:
		return
	select_cell(cell)
	if cell.kind == InventoryCell.Kind.EQUIPMENT:
		unequip_slot(cell.index)
	else:
		use_selected()


## Uses (consumable) or equips (weapon, armour) the selected bag item, or
## takes off the selected worn one.
func use_selected() -> bool:
	if selected == null or selected.locked:
		return false
	if selected.kind == InventoryCell.Kind.EQUIPMENT:
		return unequip_slot(selected.index) != null
	var stack := inventory.get_slot(selected.index) if inventory != null else null
	if stack == null:
		return false
	if stack.item is ConsumableData:
		return inventory.use_slot(selected.index)
	if equipment != null and EquipmentComponent.can_equip(stack.item):
		return equipment.equip_from_slot(selected.index)
	return false


## Drops one of the selected item (bag) or the selected worn item.
func drop_selected() -> ItemPickup:
	if selected == null or selected.locked:
		return null
	if selected.kind == InventoryCell.Kind.BAG:
		return _drop_from_bag(selected.index, 1)
	return _drop_from_slot(selected.index)


func unequip_slot(slot: EquipmentComponent.Slot) -> ItemData:
	if equipment == null:
		return null
	return equipment.unequip(slot)


## Whether [param data] may be dropped on [param target].
func can_drop(data: Variant, target: InventoryCell) -> bool:
	if target.locked or not data is InventoryDragData or _get_dragged_item(data) == null:
		return false
	var drag := data as InventoryDragData
	if target.kind == InventoryCell.Kind.BAG:
		return true
	# Onto an equipment slot: only from the bag, and only what fits there.
	return (
		drag.is_from_bag()
		and equipment != null
		and equipment.can_equip_into(_get_dragged_item(drag), target.index)
	)


func handle_drop(data: Variant, target: InventoryCell) -> bool:
	if not can_drop(data, target):
		return false
	var drag := data as InventoryDragData
	var ok := false
	if target.kind == InventoryCell.Kind.EQUIPMENT:
		ok = equipment.equip_from_slot(drag.index, target.index)
	elif drag.is_from_bag():
		ok = inventory.move_slot(drag.index, target.index)
	else:
		ok = equipment.unequip_to(drag.index, target.index) != null
	select_cell(target)
	return ok


func can_drop_to_world(data: Variant) -> bool:
	return data is InventoryDragData and _get_dragged_item(data) != null and owner_creature != null


## Drops a dragged bag stack (all of it) or worn item into the world.
func drop_payload_to_world(data: Variant) -> ItemPickup:
	if not can_drop_to_world(data):
		return null
	var drag := data as InventoryDragData
	if drag.is_from_bag():
		return _drop_from_bag(drag.index, inventory.get_slot(drag.index).count)
	return _drop_from_slot(drag.index)


## Tosses [param count] of [param item] out in front of the owner as an
## ItemPickup; physics lands it.
func spawn_pickup(item: ItemData, count: int) -> ItemPickup:
	var pickup := pickup_scene.instantiate() as ItemPickup
	pickup.item = item
	pickup.count = count
	var world := drop_parent if drop_parent != null else owner_creature.get_parent()
	world.add_child(pickup)
	var forward := -owner_creature.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	if forward == Vector3.ZERO:
		forward = Vector3.FORWARD
	pickup.global_position = (
		owner_creature.global_position + forward * drop_distance + Vector3.UP * drop_height
	)
	# It must not land on or lean against whoever dropped it.
	if owner_creature is PhysicsBody3D:
		pickup.add_collision_exception_with(owner_creature)
	pickup.toss(
		forward * 0.6 + Vector3.UP * 1.0,
		Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	)
	return pickup


func refresh() -> void:
	if not is_node_ready():
		return
	grid.bag = inventory
	weight_label.text = _weight_text(inventory, "overloaded: slower stamina")
	for slot in slot_cells:
		var item := equipment.get_equipped(slot) if equipment != null else null
		var reserved := (
			slot == EquipmentComponent.Slot.OFF_HAND
			and equipment != null
			and equipment.is_off_hand_locked()
		)
		if reserved:
			item = equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND)
		var cell := slot_cells[slot]
		cell.show_item(item, 1, _get_slot_caption(slot))
		cell.set_locked(reserved)
		cell.set_selected(cell == selected)
	_refresh_details()


func _get_hint() -> String:
	return "Drag items between the bag and your slots. Drag one off the panel to drop it."


func get_cell_item(cell: InventoryCell) -> ItemData:
	return null if is_instance_valid(cell) and cell.locked else super(cell)


func _refresh_details() -> void:
	super()
	if not is_node_ready():
		return
	var item := get_cell_item(selected) if is_instance_valid(selected) else null
	use_button.disabled = true
	use_button.text = "Use"
	drop_button.disabled = item == null
	if item == null:
		return
	if selected.kind == InventoryCell.Kind.EQUIPMENT:
		use_button.text = "Unequip"
		use_button.disabled = false
	elif item is ConsumableData:
		use_button.text = (item as ConsumableData).use_verb
		use_button.disabled = false
	elif equipment != null and equipment.can_equip_into(item, EquipmentComponent.slot_for(item)):
		use_button.text = "Equip"
		use_button.disabled = false


func _get_dragged_item(drag: InventoryDragData) -> ItemData:
	if drag.is_from_bag():
		var stack := inventory.get_slot(drag.index) if inventory != null else null
		return stack.item if stack != null else null
	return equipment.get_equipped(drag.index) if equipment != null else null


func _drop_from_bag(index: int, amount: int) -> ItemPickup:
	var stack := inventory.get_slot(index) if inventory != null else null
	if stack == null or owner_creature == null:
		return null
	var item := stack.item
	var taken := inventory.remove_from_slot(index, amount)
	if taken == 0:
		return null
	return spawn_pickup(item, taken)


func _drop_from_slot(slot: EquipmentComponent.Slot) -> ItemPickup:
	if equipment == null or owner_creature == null:
		return null
	var item := equipment.unequip(slot)
	if item == null:
		return null
	inventory.remove_item(item, 1)
	return spawn_pickup(item, 1)


func _get_slot_parent(slot: EquipmentComponent.Slot) -> Control:
	match slot:
		EquipmentComponent.Slot.MAIN_HAND, \
		EquipmentComponent.Slot.OFF_HAND, \
		EquipmentComponent.Slot.HANDS, \
		EquipmentComponent.Slot.CLOAK:
			return %RightSlots
		_:
			return %LeftSlots


func _get_slot_caption(slot: EquipmentComponent.Slot) -> String:
	match slot:
		EquipmentComponent.Slot.MAIN_HAND:
			return "Main"
		EquipmentComponent.Slot.OFF_HAND:
			return "Off"
		_:
			return EquipmentComponent.slot_name(slot)


func _on_equipment_changed(slot: EquipmentComponent.Slot, _item: ItemData) -> void:
	refresh()
	if slot == EquipmentComponent.Slot.MAIN_HAND and is_open():
		preview.sync_weapon()
	elif is_open():
		preview.sync_clothing()
