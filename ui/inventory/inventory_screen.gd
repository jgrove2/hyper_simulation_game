class_name InventoryScreen
extends CanvasLayer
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

## Blocked while this is open. Optional.
@export var pause_menu: PauseMenu
## Spawned for dropped items.
@export var pickup_scene: PackedScene = preload("res://entities/pickups/item_pickup.tscn")
## Dropped items appear this far in front of the owner and this high, then
## are tossed forward and fall as physics objects.
@export var drop_distance: float = 0.5
@export var drop_height: float = 0.7
## Where dropped items go (the Game sets the current world). Null = next to
## the owner, under its parent.
@export var drop_parent: Node

var owner_creature: Node3D
var inventory: InventoryComponent
var equipment: EquipmentComponent
## Bag cells, by index.
var cells: Array[InventoryCell] = []
## Equipment slot cells, by EquipmentComponent.Slot.
var slot_cells: Dictionary = {}
## The selected cell (bag or equipment), or null.
var selected: InventoryCell

var _pause_was_allowed: bool = true

@onready var grid: GridContainer = %Grid
@onready var weight_label: Label = %WeightLabel
@onready var name_label: Label = %NameLabel
@onready var description_label: Label = %DescriptionLabel
@onready var use_button: Button = %UseButton
@onready var drop_button: Button = %DropButton
@onready var preview: PlayerPreview = %Preview
@onready var world_drop: WorldDropArea = $Dim


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	world_drop.screen = self
	for slot in EquipmentComponent.Slot.values():
		var cell := InventoryCell.new()
		cell.kind = InventoryCell.Kind.EQUIPMENT
		cell.index = slot
		cell.screen = self
		cell.name = "Slot" + String(EquipmentComponent.Slot.keys()[slot]).to_pascal_case()
		slot_cells[slot] = cell
		_slot_parent(slot).add_child(cell)
	use_button.pressed.connect(use_selected)
	drop_button.pressed.connect(drop_selected)
	refresh()


## Shows [param creature]'s InventoryComponent and EquipmentComponent.
func bind(creature: Node3D) -> void:
	if inventory != null and inventory.changed.is_connected(refresh):
		inventory.changed.disconnect(refresh)
	if equipment != null and equipment.equipment_changed.is_connected(_on_equipment_changed):
		equipment.equipment_changed.disconnect(_on_equipment_changed)
	owner_creature = creature
	inventory = (
		creature.get_node_or_null(^"InventoryComponent") as InventoryComponent
		if creature != null
		else null
	)
	equipment = (
		creature.get_node_or_null(^"EquipmentComponent") as EquipmentComponent
		if creature != null
		else null
	)
	if inventory != null:
		inventory.changed.connect(refresh)
	if equipment != null:
		equipment.equipment_changed.connect(_on_equipment_changed)
	selected = null
	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"inventory"):
		get_viewport().set_input_as_handled()
		toggle()
	elif is_open() and event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		close()


func is_open() -> bool:
	return visible


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func open() -> void:
	if is_open() or inventory == null:
		return
	if pause_menu != null and (pause_menu.is_open() or not pause_menu.can_pause):
		return
	var health := owner_creature.get_node_or_null(^"HealthComponent") as HealthComponent
	if health != null and health.is_dead():
		return
	if pause_menu != null:
		_pause_was_allowed = pause_menu.can_pause
		pause_menu.can_pause = false
	refresh()
	show()
	get_tree().paused = true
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
	get_tree().paused = false
	if pause_menu != null:
		pause_menu.can_pause = _pause_was_allowed
	closed.emit()


# --- Selection and actions ---------------------------------------------------


func select_cell(cell: InventoryCell) -> void:
	if selected != null and is_instance_valid(selected):
		selected.set_selected(false)
	selected = cell
	if selected != null:
		selected.set_selected(true)
	_refresh_details()


## Selects bag cell [param index].
func select_index(index: int) -> void:
	if index >= 0 and index < cells.size():
		select_cell(cells[index])


## The bag stack of the selected cell, or null (also for equipment slots).
func get_selected_stack() -> ItemStack:
	if selected == null or selected.kind != InventoryCell.Kind.BAG or inventory == null:
		return null
	return inventory.get_slot(selected.index)


## The item shown in [param cell], or null.
func get_cell_item(cell: InventoryCell) -> ItemData:
	if cell.kind == InventoryCell.Kind.BAG:
		var stack := inventory.get_slot(cell.index) if inventory != null else null
		return stack.item if stack != null else null
	return equipment.get_equipped(cell.index) if equipment != null else null


## Double-click / Enter: use or equip a bag item, take off a worn one.
func activate_cell(cell: InventoryCell) -> void:
	select_cell(cell)
	if cell.kind == InventoryCell.Kind.EQUIPMENT:
		unequip_slot(cell.index)
	else:
		use_selected()


## Uses (consumable) or equips (weapon, armour) the selected bag item.
func use_selected() -> bool:
	var stack := get_selected_stack()
	if stack == null:
		if selected != null and selected.kind == InventoryCell.Kind.EQUIPMENT:
			return unequip_slot(selected.index) != null
		return false
	if stack.item is ConsumableData:
		return inventory.use_slot(selected.index)
	if equipment != null and EquipmentComponent.can_equip(stack.item):
		return equipment.equip_from_slot(selected.index)
	return false


## Drops one of the selected item (bag) or the selected worn item.
func drop_selected() -> ItemPickup:
	if selected == null:
		return null
	if selected.kind == InventoryCell.Kind.BAG:
		return _drop_from_bag(selected.index, 1)
	return _drop_from_slot(selected.index)


func unequip_slot(slot: EquipmentComponent.Slot) -> ItemData:
	if equipment == null:
		return null
	return equipment.unequip(slot)


# --- Drag and drop -------------------------------------------------------------


static func is_payload(data: Variant) -> bool:
	return data is Dictionary and (data as Dictionary).get("inventory_drag", false)


## Whether [param data] may be dropped on [param target].
func can_drop(data: Variant, target: InventoryCell) -> bool:
	if not is_payload(data):
		return false
	var item := _payload_item(data)
	if item == null:
		return false
	if target.kind == InventoryCell.Kind.BAG:
		return true
	# Onto an equipment slot: only from the bag, and only what fits there.
	return data.kind == InventoryCell.Kind.BAG and EquipmentComponent.slot_for(item) == target.index


func handle_drop(data: Variant, target: InventoryCell) -> bool:
	if not can_drop(data, target):
		return false
	var from_bag: bool = data.kind == InventoryCell.Kind.BAG
	var ok := false
	if target.kind == InventoryCell.Kind.BAG:
		if from_bag:
			ok = inventory.move_slot(data.index, target.index)
		else:
			ok = equipment.unequip_to(data.index, target.index) != null
	else:
		ok = equipment.equip_from_slot(data.index)
	select_cell(target)
	return ok


func can_drop_to_world(data: Variant) -> bool:
	return is_payload(data) and _payload_item(data) != null and owner_creature != null


## Drops a dragged bag stack (all of it) or worn item into the world.
func drop_payload_to_world(data: Variant) -> ItemPickup:
	if not can_drop_to_world(data):
		return null
	if data.kind == InventoryCell.Kind.BAG:
		var stack := inventory.get_slot(data.index)
		return _drop_from_bag(data.index, stack.count)
	return _drop_from_slot(data.index)


func _payload_item(data: Variant) -> ItemData:
	if data.kind == InventoryCell.Kind.BAG:
		var stack := inventory.get_slot(data.index) if inventory != null else null
		return stack.item if stack != null else null
	return equipment.get_equipped(data.index) if equipment != null else null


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


# --- Drawing -------------------------------------------------------------------


func refresh() -> void:
	if not is_node_ready():
		return
	_sync_cells()
	if inventory != null:
		for i in cells.size():
			var stack := inventory.get_slot(i)
			cells[i].show_item(
				stack.item if stack != null else null, stack.count if stack != null else 0
			)
		weight_label.text = (
			"Weight %.1f / %.1f%s"
			% [
				inventory.get_total_weight(),
				inventory.carry_capacity,
				"  (overloaded: slower stamina)" if inventory.is_overloaded() else ""
			]
		)
	else:
		weight_label.text = ""
	for slot in slot_cells:
		var item: ItemData = equipment.get_equipped(slot) if equipment != null else null
		(slot_cells[slot] as InventoryCell).show_item(item, 1, _slot_caption(slot))
	_refresh_details()


func _sync_cells() -> void:
	var wanted := inventory.get_slot_count() if inventory != null else 0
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


func _refresh_details() -> void:
	if not is_node_ready():
		return
	var item: ItemData = (
		get_cell_item(selected) if selected != null and is_instance_valid(selected) else null
	)
	use_button.disabled = true
	use_button.text = "Use"
	drop_button.disabled = item == null
	if item == null:
		name_label.text = ""
		description_label.text = (
			"Drag items between the bag and your slots. Drag one off the panel to drop it."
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
	if selected.kind == InventoryCell.Kind.EQUIPMENT:
		use_button.text = "Unequip"
		use_button.disabled = false
	elif item is ConsumableData:
		use_button.text = (item as ConsumableData).use_verb
		use_button.disabled = false
	elif equipment != null and EquipmentComponent.can_equip(item):
		use_button.text = "Equip"
		use_button.disabled = false


func _slot_parent(slot: int) -> Control:
	match slot:
		EquipmentComponent.Slot.MAIN_HAND, \
		EquipmentComponent.Slot.OFF_HAND, \
		EquipmentComponent.Slot.HANDS:
			return %RightSlots
		_:
			return %LeftSlots


static func _slot_caption(slot: int) -> String:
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
