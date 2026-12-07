extends GdUnitTestSuite
## Moving stacks between two bags (the loot menu) and within one.

const SWORD := preload("res://items/weapons/generic_sword.tres")
const POTION := preload("res://items/consumables/health_potion.tres")
const BREAD := preload("res://items/consumables/bread.tres")
const VEST := preload("res://items/equipment/leather_vest.tres")

var _player: InventoryComponent
var _chest: InventoryComponent


func before_test() -> void:
	_player = auto_free(InventoryComponent.new())
	_chest = auto_free(InventoryComponent.new())
	add_child(_player)
	add_child(_chest)


func test_move_to_empty_cell_moves_whole_stack() -> void:
	_chest.add_item_at(3, POTION, 2)
	assert_bool(ItemTransfer.move(_chest, 3, _player, 5)).is_true()
	assert_object(_chest.get_slot(3)).is_null()
	assert_object(_player.get_slot(5).item).is_same(POTION)
	assert_int(_player.get_slot(5).count).is_equal(2)
	assert_bool(_chest.is_empty()).is_true()


func test_move_onto_same_item_merges() -> void:
	_player.add_item_at(0, POTION, 1)
	_chest.add_item_at(0, POTION, 2)
	assert_bool(ItemTransfer.move(_chest, 0, _player, 0)).is_true()
	assert_int(_player.get_slot(0).count).is_equal(3)
	assert_bool(_chest.is_empty()).is_true()


func test_merge_leaves_what_does_not_fit_behind() -> void:
	var full := POTION.max_stack
	_player.add_item_at(0, POTION, full - 1)
	_chest.add_item_at(0, POTION, 3)
	assert_bool(ItemTransfer.move(_chest, 0, _player, 0)).is_true()
	assert_int(_player.get_slot(0).count).is_equal(full)
	assert_int(_chest.get_slot(0).count).is_equal(2)


func test_move_onto_other_item_swaps() -> void:
	_player.add_item_at(2, BREAD, 1)
	_chest.add_item_at(4, SWORD, 1)
	assert_bool(ItemTransfer.move(_chest, 4, _player, 2)).is_true()
	assert_object(_player.get_slot(2).item).is_same(SWORD)
	assert_object(_chest.get_slot(4).item).is_same(BREAD)
	assert_int(_player.count_of(BREAD)).is_equal(0)


func test_move_within_one_bag_is_move_slot() -> void:
	_player.add_item_at(0, VEST, 1)
	assert_bool(ItemTransfer.move(_player, 0, _player, 7)).is_true()
	assert_object(_player.get_slot(0)).is_null()
	assert_object(_player.get_slot(7).item).is_same(VEST)


func test_empty_cell_or_missing_bag_moves_nothing() -> void:
	assert_bool(ItemTransfer.move(_chest, 0, _player, 0)).is_false()
	_chest.add_item(BREAD)
	assert_bool(ItemTransfer.move(_chest, 0, null, 0)).is_false()
	assert_bool(ItemTransfer.move(null, 0, _player, 0)).is_false()
	assert_int(_chest.count_of(BREAD)).is_equal(1)


func test_move_outside_the_grid_goes_anywhere() -> void:
	_player.add_item(BREAD)
	_chest.add_item(SWORD)
	assert_bool(ItemTransfer.move(_chest, 0, _player, -1)).is_true()
	assert_int(_player.count_of(SWORD)).is_equal(1)
	assert_object(_player.get_slot(1).item).is_same(SWORD)


func test_quick_move_tops_up_stacks_first() -> void:
	_player.add_item_at(6, POTION, 1)
	_chest.add_item(POTION, 2)
	assert_bool(ItemTransfer.quick_move(_chest, 0, _player)).is_true()
	assert_int(_player.get_slot(6).count).is_equal(3)
	assert_bool(_chest.is_empty()).is_true()
	assert_bool(ItemTransfer.quick_move(_chest, 0, _player)).is_false()


func test_move_all_empties_the_container() -> void:
	_chest.add_item(SWORD)
	_chest.add_item(POTION, 2)
	_chest.add_item(BREAD, 1)
	var moved := ItemTransfer.move_all(_chest, _player)
	assert_int(moved).is_equal(4)
	assert_bool(_chest.is_empty()).is_true()
	assert_int(_player.count_of(POTION)).is_equal(2)
	assert_int(_player.count_of(SWORD)).is_equal(1)
	assert_int(ItemTransfer.move_all(_chest, _player)).is_equal(0)


func test_weight_follows_the_items() -> void:
	_chest.add_item(SWORD)
	var weight := _chest.get_bag_weight()
	ItemTransfer.move(_chest, 0, _player, 0)
	assert_float(_player.get_bag_weight()).is_equal_approx(weight, 0.001)
	assert_float(_chest.get_bag_weight()).is_equal_approx(0.0, 0.001)


func test_fixed_inventory_reports_partial_bulk_move() -> void:
	var box: InventoryComponent = auto_free(InventoryComponent.new())
	box.fixed_size = true
	box.grid_size = 1
	add_child(box)
	box.add_item(POTION, POTION.max_stack - 1)
	_player.add_item(POTION, 3)
	_player.add_item(VEST)
	assert_int(ItemTransfer.move_all(_player, box)).is_equal(1)
	assert_int(box.get_slot_count()).is_equal(1)
	assert_int(box.count_of(POTION)).is_equal(POTION.max_stack)
	assert_int(_player.count_of(POTION)).is_equal(2)
	assert_int(_player.count_of(VEST)).is_equal(1)


func test_rack_rejects_both_directions_of_an_invalid_swap() -> void:
	var rack: InventoryComponent = auto_free(InventoryComponent.new())
	rack.fixed_size = true
	rack.weapons_only = true
	rack.grid_size = 1
	add_child(rack)
	rack.add_item(SWORD)
	_player.add_item(POTION, 2)
	assert_bool(ItemTransfer.move(_player, 0, rack, 0)).is_false()
	assert_bool(ItemTransfer.move(rack, 0, _player, 0)).is_false()
	assert_bool(ItemTransfer.quick_move(_player, 0, rack)).is_false()
	assert_int(rack.count_of(SWORD)).is_equal(1)
	assert_int(_player.count_of(POTION)).is_equal(2)
