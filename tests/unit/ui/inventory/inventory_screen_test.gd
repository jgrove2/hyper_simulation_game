extends GdUnitTestSuite
## The inventory screen: pausing, the bag and equipment grid, icons and drag and drop.

const SCREEN := preload("res://ui/inventory/inventory_screen.tscn")
const PAUSE_MENU := preload("res://ui/menus/pause_menu/pause_menu.tscn")
const PLAYER := preload("res://entities/characters/player/player.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const DAGGER := preload("res://items/weapons/generic_dagger.tres")
const HALBERD := preload("res://items/weapons/generic_halberd.tres")
const LONGSWORD := preload("res://items/weapons/iron_longsword.tres")
const POTION := preload("res://items/consumables/health_potion.tres")
const BREAD := preload("res://items/consumables/bread.tres")
const VEST := preload("res://items/equipment/leather_vest.tres")
const CAP := preload("res://items/equipment/leather_cap.tres")
const SHIELD := preload("res://items/shields/wooden_shield.tres")

var _world: Node3D
var _screen: InventoryScreen
var _pause: PauseMenu
var _player: VoidCreature
var _inventory: InventoryComponent
var _equipment: EquipmentComponent


func before_test() -> void:
	_world = Node3D.new()
	add_child(_world)
	_player = PLAYER.instantiate() as VoidCreature
	_world.add_child(_player)
	_inventory = _player.get_node("InventoryComponent") as InventoryComponent
	_equipment = _player.get_node("EquipmentComponent") as EquipmentComponent
	_pause = PAUSE_MENU.instantiate()
	_pause.use_router = false
	add_child(_pause)
	_screen = SCREEN.instantiate()
	_screen.pause_menu = _pause
	add_child(_screen)
	_screen.bind(_player)


func after_test() -> void:
	_screen.free()
	_pause.free()
	_world.free()
	get_tree().paused = false


func _action(name: StringName) -> InputEventAction:
	var event := InputEventAction.new()
	event.action = name
	event.pressed = true
	return event


func _bag(index: int) -> InventoryDragData:
	return _screen.cells[index].get_payload()


func _slot(slot: EquipmentComponent.Slot) -> InventoryCell:
	return _screen.slot_cells[slot]


func test_open_pauses_and_blocks_pause_menu() -> void:
	_screen.open()
	assert_bool(_screen.is_open()).is_true()
	assert_bool(get_tree().paused).is_true()
	_pause.open()
	assert_bool(_pause.is_open()).is_false()
	_screen.close()
	assert_bool(get_tree().paused).is_false()
	assert_bool(_pause.can_pause).is_true()


func test_inventory_action_toggles_and_escape_closes() -> void:
	_screen._unhandled_input(_action(&"inventory"))
	assert_bool(_screen.is_open()).is_true()
	_screen._unhandled_input(_action(&"pause"))
	assert_bool(_screen.is_open()).is_false()


func test_cannot_open_over_pause_menu_or_when_dead() -> void:
	_pause.open()
	_screen.open()
	assert_bool(_screen.is_open()).is_false()
	_pause.close()
	_player.health.take_damage(10000.0)
	_screen.open()
	assert_bool(_screen.is_open()).is_false()


func test_grid_has_a_cell_per_bag_slot_and_one_per_equipment_slot() -> void:
	assert_int(_screen.cells.size()).is_equal(40)
	assert_int(_screen.grid.columns).is_equal(8)
	assert_int(_screen.slot_cells.size()).is_equal(EquipmentComponent.Slot.size())


func test_cells_show_icons_and_counts() -> void:
	_inventory.add_item(POTION, 3)
	_inventory.add_item(SWORD)
	assert_object(_screen.cells[0].get_icon_texture()).is_not_null()
	assert_str(_screen.cells[0].get_count_text()).is_equal("3")
	assert_str(_screen.cells[1].get_count_text()).is_equal("")
	assert_object(_screen.cells[2].get_icon_texture()).is_null()
	assert_str(_screen.weight_label.text).starts_with("Weight 4.5 /")


func test_items_with_models_get_rendered_icons() -> void:
	# The sword has a 3D model: its icon is a live render of it.
	assert_object(SWORD.get_world_model()).is_not_null()
	assert_bool(ItemIcons.is_render(ItemIcons.get_icon(SWORD))).is_true()
	assert_object(ItemIcons.get_icon(SWORD)).is_same(ItemIcons.get_icon(SWORD))
	# Full resolution, not pixel art: bigger than a cell and drawn smooth.
	assert_int(ItemIcons.get_icon(SWORD).get_width()).is_greater_equal(int(InventoryCell.SIZE.x))
	_inventory.add_item(SWORD)
	assert_int(_screen.cells[0].get_icon_texture().get_width()).is_equal(ItemIcons.RENDER_SIZE)
	# No model yet: the placeholder pixel icon by id.
	assert_object(CAP.get_world_model()).is_null()
	assert_str(ItemIcons.get_icon(CAP).resource_path).is_equal("res://assets/items/icons/leather_cap.png")
	for item in [POTION, BREAD, VEST]:
		assert_object(ItemIcons.get_icon(item)).is_not_null()


func test_static_size_does_not_grow_with_items() -> void:
	var panel := _screen.get_node("Center/Panel") as Control
	var before := panel.get_combined_minimum_size()
	_inventory.add_item(VEST, 60)  # grows the bag past 40 cells
	assert_int(_screen.cells.size()).is_greater(40)
	assert_vector(panel.get_combined_minimum_size()).is_equal(before)


func test_drag_cell_to_empty_cell_moves_it() -> void:
	_inventory.add_item(POTION, 2)
	assert_bool(_screen.handle_drop(_bag(0), _screen.cells[10])).is_true()
	assert_object(_inventory.get_slot(0)).is_null()
	assert_int(_inventory.get_slot(10).count).is_equal(2)


func test_drag_onto_other_item_swaps() -> void:
	_inventory.add_item(POTION)
	_inventory.add_item(SWORD)
	_screen.handle_drop(_bag(0), _screen.cells[1])
	assert_object(_inventory.get_slot(0).item).is_same(SWORD)
	assert_object(_inventory.get_slot(1).item).is_same(POTION)


func test_drag_to_matching_slot_equips_and_back_unequips() -> void:
	_inventory.add_item(VEST)
	assert_bool(_screen.can_drop(_bag(0), _slot(EquipmentComponent.Slot.HEAD))).is_false()
	assert_bool(_screen.handle_drop(_bag(0), _slot(EquipmentComponent.Slot.BODY))).is_true()
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.BODY)).is_same(VEST)
	assert_object(_inventory.get_slot(0)).is_null()
	assert_object(_slot(EquipmentComponent.Slot.BODY).get_icon_texture()).is_not_null()
	var payload := _slot(EquipmentComponent.Slot.BODY).get_payload()
	assert_bool(_screen.handle_drop(payload, _screen.cells[7])).is_true()
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.BODY)).is_null()
	assert_object(_inventory.get_slot(7).item).is_same(VEST)


func test_drag_weapon_to_main_hand() -> void:
	_inventory.add_item(SWORD)
	_screen.handle_drop(_bag(0), _slot(EquipmentComponent.Slot.MAIN_HAND))
	assert_object(_player.weapon.weapon).is_same(SWORD)


func test_drag_shield_to_off_hand_equips_it_and_the_preview_shows_it() -> void:
	_screen.open()
	_inventory.add_item(SHIELD)
	assert_bool(_screen.can_drop(_bag(0), _slot(EquipmentComponent.Slot.MAIN_HAND))).is_false()
	assert_bool(_screen.handle_drop(_bag(0), _slot(EquipmentComponent.Slot.OFF_HAND))).is_true()
	assert_object(_player.off_hand.shield).is_same(SHIELD)
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.OFF_HAND)).is_same(SHIELD)
	assert_object(_inventory.get_slot(0)).is_null()
	assert_object(_slot(EquipmentComponent.Slot.OFF_HAND).get_icon_texture()).is_not_null()
	var body := _screen.preview.body
	assert_object(body.off_hand.shield).is_same(SHIELD)
	var shield_visual := body.get_node("ShieldVisualComponent") as ShieldVisualComponent
	assert_bool(shield_visual.get_shield_nodes().is_empty()).is_false()
	# Dragged back out: gone from the player and the copy.
	_screen.handle_drop(_slot(EquipmentComponent.Slot.OFF_HAND).get_payload(), _screen.cells[5])
	assert_object(_player.off_hand.shield).is_null()
	assert_object(body.off_hand.shield).is_null()
	assert_object(_inventory.get_slot(5).item).is_same(SHIELD)
	_screen.close()


func test_shield_icon_is_a_render_of_its_model() -> void:
	assert_object(SHIELD.get_world_model()).is_same(SHIELD.model_scene)
	assert_bool(ItemIcons.is_render(ItemIcons.get_icon(SHIELD))).is_true()


func test_two_handed_weapons_lock_off_hand_and_show_the_main_hand_icon() -> void:
	_screen.open()
	var off := _slot(EquipmentComponent.Slot.OFF_HAND)
	var main := _slot(EquipmentComponent.Slot.MAIN_HAND)
	_inventory.add_item_at(10, SHIELD)
	_inventory.add_item_at(11, HALBERD)
	assert_bool(_screen.handle_drop(_bag(10), off)).is_true()
	assert_bool(_screen.handle_drop(_bag(11), main)).is_true()
	assert_bool(off.locked).is_true()
	assert_object(off.item).is_same(HALBERD)
	assert_object(off.get_icon_texture()).is_same(main.get_icon_texture())
	assert_object(off.get_payload()).is_null()
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.OFF_HAND)).is_null()
	assert_int(_inventory.count_of(SHIELD)).is_equal(1)
	_inventory.add_item_at(12, DAGGER)
	assert_bool(_screen.can_drop(_bag(12), off)).is_false()
	assert_object(_screen.unequip_slot(EquipmentComponent.Slot.MAIN_HAND)).is_same(HALBERD)
	assert_bool(off.locked).is_false()
	assert_object(off.item).is_null()
	assert_bool(_screen.handle_drop(_bag(12), off)).is_true()
	assert_object(_player.off_hand.weapon).is_same(DAGGER)
	assert_object(_screen.preview.body.off_hand.weapon).is_same(DAGGER)
	_inventory.add_item_at(13, LONGSWORD)
	_screen.select_index(13)
	assert_bool(_screen.use_selected()).is_true()
	assert_bool(off.locked).is_true()
	assert_object(off.item).is_same(LONGSWORD)
	assert_object(off.get_icon_texture()).is_same(main.get_icon_texture())
	assert_object(_player.off_hand.weapon).is_null()
	assert_int(_inventory.count_of(DAGGER)).is_equal(1)
	_screen.close()


func test_cannot_drop_slot_onto_slot_or_consumable_onto_slot() -> void:
	_inventory.add_item(POTION)
	for slot in EquipmentComponent.Slot.values():
		assert_bool(_screen.can_drop(_bag(0), _slot(slot))).is_false()
	_equipment.equip(CAP)
	(
		assert_bool(
			_screen.can_drop(
				_slot(EquipmentComponent.Slot.HEAD).get_payload(),
				_slot(EquipmentComponent.Slot.HEAD)
			)
		)
		. is_false()
	)


func test_drag_off_panel_drops_whole_stack_in_world() -> void:
	_inventory.add_item(POTION, 3)
	assert_bool(_screen.can_drop_to_world(_bag(0))).is_true()
	var pickup := _screen.drop_payload_to_world(_bag(0))
	assert_object(pickup).is_not_null()
	# The ground holds no stacks: it splits into singles at the end of the frame.
	await get_tree().process_frame
	var singles := 0
	for child in _world.get_children():
		if child is ItemPickup and (child as ItemPickup).item == POTION:
			assert_int((child as ItemPickup).count).is_equal(1)
			singles += 1
	assert_int(singles).is_equal(3)
	assert_int(_inventory.count_of(POTION)).is_equal(0)


func test_drag_worn_item_off_panel_drops_it() -> void:
	_equipment.equip(CAP)
	var pickup := _screen.drop_payload_to_world(_slot(EquipmentComponent.Slot.HEAD).get_payload())
	assert_object(pickup.item).is_same(CAP)
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.HEAD)).is_null()
	assert_int(_inventory.count_of(CAP)).is_equal(0)


func test_use_drinks_potion_from_selected_cell() -> void:
	_inventory.add_item(POTION, 2)
	_player.health.take_damage(50.0)
	_screen.select_index(0)
	assert_str(_screen.use_button.text).is_equal("Drink")
	assert_bool(_screen.use_selected()).is_true()
	assert_int(_inventory.count_of(POTION)).is_equal(1)
	assert_float(_player.health.current_health).is_greater(50.0)


func test_activate_equips_and_activating_slot_unequips() -> void:
	_inventory.add_item(VEST)
	_screen.activate_cell(_screen.cells[0])
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.BODY)).is_same(VEST)
	_screen.activate_cell(_slot(EquipmentComponent.Slot.BODY))
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.BODY)).is_null()
	assert_int(_inventory.count_of(VEST)).is_equal(1)


func test_drop_button_drops_one() -> void:
	_inventory.add_item(POTION, 2)
	_screen.select_index(0)
	var pickup := _screen.drop_selected()
	assert_int(pickup.count).is_equal(1)
	assert_int(_inventory.count_of(POTION)).is_equal(1)
	assert_float(pickup.global_position.distance_to(_player.global_position)).is_less(1.5)


func test_preview_shows_a_copy_with_the_held_weapon() -> void:
	_equipment.equip(SWORD)
	_screen.open()
	var body := _screen.preview.body
	assert_object(body).is_not_null()
	assert_object(body.weapon.weapon).is_same(SWORD)
	assert_bool(body.is_in_group(&"grass_trampler")).is_false()
	assert_object(body.get_viewport()).is_same(_screen.preview.get_node("Viewport"))
	_inventory.add_item(load("res://items/weapons/generic_spear.tres"))
	_screen.handle_drop(_bag(0), _slot(EquipmentComponent.Slot.MAIN_HAND))
	assert_object(body.weapon.weapon.id).is_equal(&"generic_spear")
	_screen.preview.turn(PI / 2.0 - _screen.preview.start_yaw)
	assert_vector(body.facing.aim_vector).is_equal_approx(Vector3(1, 0, 0), Vector3.ONE * 0.01)
	_screen.close()
	assert_object(_screen.preview.body).is_null()


func test_equipping_a_weapon_keeps_it_holstered_like_the_player() -> void:
	_equipment.equip(SWORD)
	_player.weapon_visual.draw(false)
	# A second weapon with a model: the spear has none, so nothing would show
	# (and equipping it would put drawn back to false by itself).
	var other := SWORD.duplicate() as WeaponData
	other.id = &"other_sword"
	_inventory.add_item(other)
	_screen.handle_drop(_bag(0), _slot(EquipmentComponent.Slot.MAIN_HAND))
	assert_bool(_player.weapon_visual.drawn).is_false()
	_screen.open()
	assert_bool(_screen.preview.body.weapon_visual.drawn).is_false()
	assert_object(_screen.preview.body.weapon_visual.get_shown_weapon()).is_not_null()
	assert_bool(_screen.preview.body.weapon_visual.get_weapon_nodes().is_empty()).is_false()
	_screen.close()


## Moves the mouse over the preview with the left button down.
func _drag_preview(ctrl: bool) -> void:
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.relative = Vector2(20, 0)
	motion.ctrl_pressed = ctrl
	_screen.preview._gui_input(motion)


func test_preview_turns_only_while_ctrl_is_held() -> void:
	_screen.open()
	var preview := _screen.preview
	_drag_preview(false)
	assert_float(preview.yaw).is_equal_approx(preview.start_yaw, 0.0001)
	_drag_preview(true)
	var turned := preview.start_yaw + 20.0 * preview.turn_per_pixel
	assert_float(preview.yaw).is_equal_approx(turned, 0.0001)
	# Letting go of Ctrl mid-drag stops it.
	_drag_preview(false)
	assert_float(preview.yaw).is_equal_approx(turned, 0.0001)
	# Ctrl without the mouse button does nothing.
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(20, 0)
	motion.ctrl_pressed = true
	preview._gui_input(motion)
	assert_float(preview.yaw).is_equal_approx(turned, 0.0001)
	_screen.close()


func test_dragging_an_item_over_the_preview_does_not_turn_it() -> void:
	_inventory.add_item(POTION)
	_screen.open()
	_screen.cells[0].force_drag(_bag(0), Control.new())
	assert_bool(get_viewport().gui_is_dragging()).is_true()
	_drag_preview(false)
	_drag_preview(true)
	assert_float(_screen.preview.yaw).is_equal_approx(_screen.preview.start_yaw, 0.0001)
	assert_bool(get_viewport().gui_is_dragging()).is_true()
	get_viewport().gui_cancel_drag()
	_screen.close()
