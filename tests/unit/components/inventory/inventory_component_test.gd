extends GdUnitTestSuite
## InventoryComponent: stacking, removing, weight and using items.

const POTION := preload("res://items/consumables/health_potion.tres")
const BREAD := preload("res://items/consumables/bread.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const VEST := preload("res://items/equipment/leather_vest.tres")

var _inventory: InventoryComponent
var _stamina: StaminaComponent
var _health: HealthComponent
var _user: Node


func before_test() -> void:
	_user = Node.new()
	add_child(_user)
	_health = HealthComponent.new()
	_health.name = "HealthComponent"
	_user.add_child(_health)
	_stamina = StaminaComponent.new()
	_stamina.name = "StaminaComponent"
	_stamina.set_physics_process(false)
	_user.add_child(_stamina)
	_inventory = InventoryComponent.new()
	_inventory.stamina = _stamina
	_inventory.carry_capacity = 10.0
	_user.add_child(_inventory)


func after_test() -> void:
	_user.free()


func test_starts_empty() -> void:
	assert_bool(_inventory.is_empty()).is_true()
	assert_float(_inventory.get_total_weight()).is_equal(0.0)
	assert_object(_inventory.user).is_same(_user)


func test_stackable_items_share_a_stack() -> void:
	_inventory.add_item(POTION, 3)
	_inventory.add_item(POTION, 2)
	assert_int(_inventory.get_stacks().size()).is_equal(1)
	assert_int(_inventory.count_of(POTION)).is_equal(5)


func test_stacks_split_at_max_stack() -> void:
	_inventory.add_item(POTION, 25)
	var sizes: Array = _inventory.get_stacks().map(func(s: ItemStack) -> int: return s.count)
	assert_array(sizes).contains_exactly([10, 10, 5])
	assert_int(_inventory.count_of(POTION)).is_equal(25)


func test_unstackable_items_get_one_entry_each() -> void:
	_inventory.add_item(SWORD, 2)
	assert_int(_inventory.get_stacks().size()).is_equal(2)


func test_remove_item_takes_from_stacks_and_drops_empty_ones() -> void:
	_inventory.add_item(POTION, 12)
	var removed: Array = []
	_inventory.item_removed.connect(func(item: ItemData, n: int) -> void: removed.append([item, n]))
	assert_int(_inventory.remove_item(POTION, 3)).is_equal(3)
	assert_int(_inventory.count_of(POTION)).is_equal(9)
	assert_int(_inventory.get_stacks().size()).is_equal(1)
	assert_int(_inventory.remove_item(POTION, 50)).is_equal(9)
	assert_bool(_inventory.is_empty()).is_true()
	assert_int(removed.size()).is_equal(2)


func test_remove_missing_item_does_nothing() -> void:
	assert_int(_inventory.remove_item(POTION)).is_equal(0)


func test_changed_signal_fires_on_add_and_remove() -> void:
	var hits := [0]
	_inventory.changed.connect(func() -> void: hits[0] += 1)
	_inventory.add_item(BREAD)
	_inventory.remove_item(BREAD)
	assert_int(hits[0]).is_equal(2)


func test_weight_sums_stacks() -> void:
	_inventory.add_item(POTION, 4)
	_inventory.add_item(SWORD)
	assert_float(_inventory.get_total_weight()).is_equal_approx(
		4 * POTION.weight + SWORD.weight, 0.001
	)


func test_no_capacity_limit_but_overload_slows_regen() -> void:
	_inventory.add_item(VEST, 2)
	assert_float(_stamina.load_regen_multiplier).is_equal(1.0)
	assert_bool(_inventory.is_overloaded()).is_false()
	_inventory.add_item(VEST, 3)  # 20 weight on a 10 capacity: one capacity over
	assert_int(_inventory.count_of(VEST)).is_equal(5)
	assert_bool(_inventory.is_overloaded()).is_true()
	assert_float(_stamina.load_regen_multiplier).is_equal_approx(0.5, 0.001)
	_inventory.remove_item(VEST, 5)
	assert_float(_stamina.load_regen_multiplier).is_equal(1.0)


func test_regen_multiplier_has_a_floor() -> void:
	_inventory.add_item(VEST, 50)
	assert_float(_inventory.get_regen_multiplier()).is_equal(_inventory.min_regen_multiplier)


func test_load_slows_stamina_regen_tick() -> void:
	_stamina.drain(50.0)
	_stamina.regen_delay = 0.0
	_stamina.tick(1.0)  # clears the cooldown
	_inventory.add_item(VEST, 5)
	var before := _stamina.current_stamina
	_stamina.tick(1.0)
	assert_float(_stamina.current_stamina - before).is_equal_approx(
		_stamina.regen_per_second * 0.5, 0.01
	)


func test_use_potion_heals_and_uses_one() -> void:
	_inventory.add_item(POTION, 2)
	_health.take_damage(40.0)
	assert_bool(_inventory.use_item(POTION)).is_true()
	assert_float(_health.current_health).is_equal_approx(90.0, 0.01)
	assert_int(_inventory.count_of(POTION)).is_equal(1)


func test_use_bread_restores_stamina() -> void:
	_inventory.add_item(BREAD)
	_stamina.drain(60.0)
	assert_bool(_inventory.use_item(BREAD)).is_true()
	assert_float(_stamina.current_stamina).is_equal_approx(80.0, 0.01)


func test_cannot_use_non_consumables_or_missing_items() -> void:
	_inventory.add_item(SWORD)
	assert_bool(_inventory.use_item(SWORD)).is_false()
	assert_bool(_inventory.use_item(POTION)).is_false()
	assert_int(_inventory.count_of(SWORD)).is_equal(1)


func test_dead_user_cannot_drink() -> void:
	_inventory.add_item(POTION)
	_health.take_damage(10000.0)
	assert_bool(_inventory.use_item(POTION)).is_false()
	assert_int(_inventory.count_of(POTION)).is_equal(1)


func test_bag_starts_with_a_40_cell_grid() -> void:
	assert_int(_inventory.get_slot_count()).is_equal(40)
	assert_object(_inventory.get_slot(0)).is_null()


func test_items_fill_first_empty_cells() -> void:
	_inventory.add_item(SWORD)
	_inventory.add_item(POTION, 2)
	assert_object(_inventory.get_slot(0).item).is_same(SWORD)
	assert_object(_inventory.get_slot(1).item).is_same(POTION)


func test_full_grid_grows_by_a_row() -> void:
	_inventory.add_item(VEST, 41)
	assert_int(_inventory.get_slot_count()).is_equal(48)
	assert_int(_inventory.count_of(VEST)).is_equal(41)


func test_move_to_empty_cell() -> void:
	_inventory.add_item(POTION, 2)
	assert_bool(_inventory.move_slot(0, 12)).is_true()
	assert_object(_inventory.get_slot(0)).is_null()
	assert_int(_inventory.get_slot(12).count).is_equal(2)


func test_move_merges_same_stackable_items() -> void:
	_inventory.add_item_at(0, POTION, 8)
	_inventory.add_item_at(5, POTION, 1)  # an empty target cell takes it
	assert_int(_inventory.get_slot(5).count).is_equal(1)
	_inventory.add_item_at(6, POTION, 5)
	_inventory.move_slot(6, 0)  # 2 fit, 3 stay behind
	assert_int(_inventory.get_slot(0).count).is_equal(10)
	assert_int(_inventory.get_slot(6).count).is_equal(3)


func test_move_swaps_different_items() -> void:
	_inventory.add_item(SWORD)
	_inventory.add_item(BREAD)
	_inventory.move_slot(0, 1)
	assert_object(_inventory.get_slot(0).item).is_same(BREAD)
	assert_object(_inventory.get_slot(1).item).is_same(SWORD)


func test_add_item_at_occupied_cell_goes_elsewhere() -> void:
	_inventory.add_item(SWORD)
	_inventory.add_item_at(0, BREAD)
	assert_object(_inventory.get_slot(0).item).is_same(SWORD)
	assert_object(_inventory.get_slot(1).item).is_same(BREAD)


func test_remove_from_slot_and_use_slot() -> void:
	_inventory.add_item_at(3, POTION, 2)
	assert_int(_inventory.remove_from_slot(3, 1)).is_equal(1)
	assert_int(_inventory.get_slot(3).count).is_equal(1)
	_health.take_damage(40.0)
	assert_bool(_inventory.use_slot(3)).is_true()
	assert_object(_inventory.get_slot(3)).is_null()
	assert_bool(_inventory.use_slot(3)).is_false()
