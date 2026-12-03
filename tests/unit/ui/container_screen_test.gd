extends GdUnitTestSuite
## The looting menu: two bags side by side, drag and drop between them,
## pausing like the inventory screen, and the keys that close it.

const SCREEN := preload("res://ui/container/container_screen.tscn")
const INVENTORY_SCREEN := preload("res://ui/inventory/inventory_screen.tscn")
const PAUSE_MENU := preload("res://ui/menus/pause_menu/pause_menu.tscn")
const PLAYER := preload("res://entities/characters/player/player.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const POTION := preload("res://items/consumables/health_potion.tres")
const BREAD := preload("res://items/consumables/bread.tres")

var _world: Node3D
var _screen: ContainerScreen
var _pause: PauseMenu
var _player: VoidCreature
var _bag: InventoryComponent
var _chest: LootableComponent


func before_test() -> void:
	_world = Node3D.new()
	add_child(_world)
	_player = PLAYER.instantiate() as VoidCreature
	_world.add_child(_player)
	_bag = _player.get_node("InventoryComponent") as InventoryComponent
	var chest_body := Node3D.new()
	var chest_bag := InventoryComponent.new()
	chest_body.add_child(chest_bag)
	_chest = LootableComponent.new()
	_chest.inventory = chest_bag
	_chest.display_name = "Void Brute"
	chest_body.add_child(_chest)
	_world.add_child(chest_body)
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


func test_open_pauses_blocks_pause_menu_and_close_restores() -> void:
	assert_bool(_screen.open_container(_chest)).is_true()
	assert_bool(_screen.is_open()).is_true()
	assert_bool(get_tree().paused).is_true()
	assert_bool(_chest.is_open).is_true()
	_pause.open()
	assert_bool(_pause.is_open()).is_false()
	_screen.close()
	assert_bool(_screen.is_open()).is_false()
	assert_bool(get_tree().paused).is_false()
	assert_bool(_pause.can_pause).is_true()
	assert_bool(_chest.is_open).is_false()


func test_shows_both_bags_and_the_container_name() -> void:
	_bag.add_item(BREAD)
	_chest.inventory.add_item_at(2, POTION, 2)
	_screen.open_container(_chest)
	assert_int(_screen.player_cells.size()).is_equal(_bag.get_slot_count())
	assert_int(_screen.container_cells.size()).is_equal(_chest.inventory.get_slot_count())
	assert_object(_screen.get_cell_item(_screen.get_player_cell(0))).is_same(BREAD)
	assert_object(_screen.get_cell_item(_screen.get_container_cell(2))).is_same(POTION)
	assert_str(_screen.get_container_cell(2).get_count_text()).is_equal("2")
	assert_str(_screen.container_title.text).is_equal("Void Brute")
	# The first thing in the container is selected.
	assert_object(_screen.selected).is_same(_screen.get_container_cell(2))
	assert_str(_screen.name_label.text).is_equal(POTION.display_name)


func test_close_keys() -> void:
	for key in [&"pause", &"inventory", &"interact", &"ui_cancel"]:
		_screen.open_container(_chest)
		_screen._input(_action(key))
		(
			assert_bool(_screen.is_open())
			. override_failure_message("%s should close it" % key)
			. is_false()
		)
		assert_bool(get_tree().paused).is_false()


func test_drag_from_container_to_player_bag() -> void:
	_chest.inventory.add_item_at(0, SWORD)
	_screen.open_container(_chest)
	var data := _screen.get_container_cell(0).get_payload()
	var target := _screen.get_player_cell(4)
	assert_bool(_screen.can_drop(data, target)).is_true()
	assert_bool(_screen.handle_drop(data, target)).is_true()
	assert_object(_bag.get_slot(4).item).is_same(SWORD)
	assert_bool(_chest.inventory.is_empty()).is_true()
	# The grids redraw.
	assert_object(_screen.get_player_cell(4).get_icon_texture()).is_not_null()
	assert_object(_screen.get_cell_item(_screen.get_container_cell(0))).is_null()
	assert_object(_screen.selected).is_same(target)


func test_drag_from_player_bag_to_container() -> void:
	_bag.add_item_at(1, BREAD)
	_screen.open_container(_chest)
	var data := _screen.get_player_cell(1).get_payload()
	assert_bool(_screen.handle_drop(data, _screen.get_container_cell(5))).is_true()
	assert_object(_chest.inventory.get_slot(5).item).is_same(BREAD)
	assert_int(_bag.count_of(BREAD)).is_equal(0)


func test_drag_within_one_side_moves_and_swaps() -> void:
	_chest.inventory.add_item_at(0, SWORD)
	_chest.inventory.add_item_at(1, BREAD)
	_screen.open_container(_chest)
	_screen.handle_drop(_screen.get_container_cell(0).get_payload(), _screen.get_container_cell(1))
	assert_object(_chest.inventory.get_slot(0).item).is_same(BREAD)
	assert_object(_chest.inventory.get_slot(1).item).is_same(SWORD)


func test_drop_from_elsewhere_or_empty_cell_is_refused() -> void:
	_screen.open_container(_chest)
	var empty := _screen.get_container_cell(0).get_payload()
	assert_bool(_screen.can_drop(empty, _screen.get_player_cell(0))).is_false()
	# A payload from the inventory screen (no source bag) is not ours.
	_bag.add_item(BREAD)
	var foreign := {
		"inventory_drag": true, "kind": InventoryCell.Kind.BAG, "index": 0, "source": null
	}
	assert_bool(_screen.can_drop(foreign, _screen.get_container_cell(0))).is_false()
	assert_bool(_screen.can_drop("not a payload", _screen.get_container_cell(0))).is_false()


func test_double_click_sends_to_other_side() -> void:
	_chest.inventory.add_item_at(3, POTION, 2)
	_screen.open_container(_chest)
	_screen.activate_cell(_screen.get_container_cell(3))
	assert_int(_bag.count_of(POTION)).is_equal(2)
	assert_bool(_chest.inventory.is_empty()).is_true()
	_screen.activate_cell(_screen.get_player_cell(0))
	assert_int(_chest.inventory.count_of(POTION)).is_equal(2)


func test_take_all_and_empty_label() -> void:
	_chest.inventory.add_item(SWORD)
	_chest.inventory.add_item(BREAD)
	_screen.open_container(_chest)
	assert_bool(_screen.take_all_button.disabled).is_false()
	assert_bool(_screen.empty_label.visible).is_false()
	assert_int(_screen.take_all()).is_equal(2)
	assert_bool(_chest.inventory.is_empty()).is_true()
	assert_int(_bag.count_of(SWORD)).is_equal(1)
	assert_bool(_screen.take_all_button.disabled).is_true()
	assert_bool(_screen.empty_label.visible).is_true()


func test_will_not_open_over_other_menus_dead_or_not_lootable() -> void:
	_pause.open()
	assert_bool(_screen.open_container(_chest)).is_false()
	_pause.close()
	var inventory_screen := INVENTORY_SCREEN.instantiate() as InventoryScreen
	inventory_screen.pause_menu = _pause
	add_child(inventory_screen)
	inventory_screen.bind(_player)
	inventory_screen.open()
	assert_bool(_screen.open_container(_chest)).is_false()
	inventory_screen.close()
	inventory_screen.free()
	_chest.enabled = false
	assert_bool(_screen.open_container(_chest)).is_false()
	_chest.enabled = true
	_player.health.take_damage(10000.0)
	assert_bool(_screen.open_container(_chest)).is_false()
	assert_bool(get_tree().paused).is_false()


func test_inventory_screen_stays_shut_while_looting() -> void:
	var inventory_screen := INVENTORY_SCREEN.instantiate() as InventoryScreen
	inventory_screen.pause_menu = _pause
	add_child(inventory_screen)
	inventory_screen.bind(_player)
	_screen.open_container(_chest)
	inventory_screen.open()
	assert_bool(inventory_screen.is_open()).is_false()
	inventory_screen.free()


func test_loot_component_request_opens_it() -> void:
	var loot := _player.get_node("LootComponent") as LootComponent
	loot.target = _chest
	assert_bool(loot.open_target()).is_true()
	assert_bool(_screen.is_open()).is_true()
	assert_object(_screen.lootable).is_same(_chest)
