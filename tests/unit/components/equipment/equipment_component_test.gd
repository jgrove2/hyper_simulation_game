extends GdUnitTestSuite
## EquipmentComponent: slots, swapping through the bag, armor and weight.

const FISTS := preload("res://items/weapons/fists.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const SPEAR := preload("res://items/weapons/generic_spear.tres")
const HALBERD := preload("res://items/weapons/generic_halberd.tres")
const CAP := preload("res://items/equipment/leather_cap.tres")
const VEST := preload("res://items/equipment/leather_vest.tres")
const POTION := preload("res://items/consumables/health_potion.tres")
const SHIELD := preload("res://items/shields/wooden_shield.tres")


class CountingAbility:
	extends ItemAbility
	var equipped := 0
	var unequipped := 0

	func on_equipped(_wearer: Node) -> void:
		equipped += 1

	func on_unequipped(_wearer: Node) -> void:
		unequipped += 1


var _root: Node
var _inventory: InventoryComponent
var _equipment: EquipmentComponent
var _weapon: WeaponComponent
var _hurtbox: HurtboxComponent
var _off_hand: OffHandComponent


func before_test() -> void:
	_root = Node.new()
	add_child(_root)
	_weapon = WeaponComponent.new()
	_weapon.unarmed = FISTS
	_root.add_child(_weapon)
	_hurtbox = HurtboxComponent.new()
	_hurtbox.armor = 2.0
	_root.add_child(_hurtbox)
	# Found by name on the wearer (the parent), like on void_creature.tscn.
	_off_hand = OffHandComponent.new()
	_off_hand.name = "OffHandComponent"
	_root.add_child(_off_hand)
	_inventory = InventoryComponent.new()
	_equipment = EquipmentComponent.new()
	_inventory.equipment = _equipment
	_equipment.inventory = _inventory
	_equipment.weapon = _weapon
	_equipment.hurtbox = _hurtbox
	_root.add_child(_equipment)
	_root.add_child(_inventory)


func after_test() -> void:
	_root.free()


func test_slot_for_items() -> void:
	assert_int(EquipmentComponent.slot_for(SWORD)).is_equal(EquipmentComponent.Slot.MAIN_HAND)
	assert_int(EquipmentComponent.slot_for(CAP)).is_equal(EquipmentComponent.Slot.HEAD)
	assert_int(EquipmentComponent.slot_for(VEST)).is_equal(EquipmentComponent.Slot.BODY)
	assert_int(EquipmentComponent.slot_for(SHIELD)).is_equal(EquipmentComponent.Slot.OFF_HAND)
	assert_int(EquipmentComponent.slot_for(POTION)).is_equal(-1)
	assert_bool(EquipmentComponent.can_equip(POTION)).is_false()


func test_main_hand_is_the_weapon_component() -> void:
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND)).is_null()
	_inventory.add_item(SWORD)
	assert_bool(_equipment.equip(SWORD)).is_true()
	assert_object(_weapon.weapon).is_same(SWORD)
	assert_int(_inventory.count_of(SWORD)).is_equal(0)
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND)).is_same(SWORD)


func test_swapping_weapons_returns_old_one_without_going_through_fists() -> void:
	_equipment.equip(SWORD)
	_inventory.add_item(SPEAR)
	var seen: Array = []
	_weapon.weapon_changed.connect(func(w: WeaponData) -> void: seen.append(w))
	_equipment.equip(SPEAR)
	assert_object(_weapon.weapon).is_same(SPEAR)
	assert_int(_inventory.count_of(SWORD)).is_equal(1)
	assert_int(_inventory.count_of(SPEAR)).is_equal(0)
	assert_array(seen).contains_exactly([SPEAR])


func test_unequip_weapon_goes_back_to_fists_and_bag() -> void:
	_equipment.equip(SWORD)
	assert_object(_equipment.unequip(EquipmentComponent.Slot.MAIN_HAND)).is_same(SWORD)
	assert_object(_weapon.weapon).is_null()
	assert_object(_weapon.get_active_weapon()).is_same(FISTS)
	assert_int(_inventory.count_of(SWORD)).is_equal(1)


func test_armor_adds_to_hurtbox_base() -> void:
	_equipment.equip(CAP)
	_equipment.equip(VEST)
	assert_float(_hurtbox.armor).is_equal_approx(2.0 + CAP.armor + VEST.armor, 0.001)
	_equipment.unequip(EquipmentComponent.Slot.HEAD)
	assert_float(_hurtbox.armor).is_equal_approx(2.0 + VEST.armor, 0.001)


func test_equipping_same_slot_swaps() -> void:
	var other := CAP.duplicate() as EquipmentData
	other.id = &"other_cap"
	_equipment.equip(CAP)
	_equipment.equip(other)
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.HEAD)).is_same(other)
	assert_int(_inventory.count_of(CAP)).is_equal(1)


func test_cannot_equip_consumables() -> void:
	assert_bool(_equipment.equip(POTION)).is_false()


func test_equipped_items_count_toward_weight() -> void:
	_equipment.equip(VEST)
	_equipment.equip(SWORD)
	assert_float(_equipment.get_equipped_weight()).is_equal_approx(
		VEST.weight + SWORD.weight, 0.001
	)
	assert_float(_inventory.get_total_weight()).is_equal_approx(VEST.weight + SWORD.weight, 0.001)


func test_signals_and_ability_hooks() -> void:
	var ability := CountingAbility.new()
	var ring := CAP.duplicate() as EquipmentData
	ring.abilities = [ability]
	var changes: Array = []
	_equipment.equipment_changed.connect(
		func(slot: int, item: ItemData) -> void: changes.append([slot, item])
	)
	_equipment.equip(ring)
	_equipment.unequip(EquipmentComponent.Slot.HEAD)
	assert_int(ability.equipped).is_equal(1)
	assert_int(ability.unequipped).is_equal(1)
	assert_array(changes).contains_exactly(
		[[EquipmentComponent.Slot.HEAD, ring], [EquipmentComponent.Slot.HEAD, null]]
	)


func test_weapon_set_directly_is_reported() -> void:
	var changes: Array = []
	_equipment.equipment_changed.connect(
		func(slot: int, item: ItemData) -> void: changes.append([slot, item])
	)
	_weapon.equip(SWORD)
	assert_array(changes).contains_exactly([[EquipmentComponent.Slot.MAIN_HAND, SWORD]])
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND)).is_same(SWORD)


func test_equip_from_slot_puts_old_item_in_that_cell() -> void:
	_equipment.equip(SWORD)
	_inventory.add_item_at(9, SPEAR)
	assert_bool(_equipment.equip_from_slot(9)).is_true()
	assert_object(_weapon.weapon).is_same(SPEAR)
	assert_object(_inventory.get_slot(9).item).is_same(SWORD)


func test_two_handed_swap_needs_room_for_both_displaced_items() -> void:
	_equipment.equip(SWORD)
	_equipment.equip(SHIELD)
	_inventory.fixed_size = true
	_inventory.add_item_at(0, HALBERD)
	for index in range(1, _inventory.get_slot_count()):
		_inventory.add_item_at(index, SWORD)
	assert_bool(_equipment.equip_from_slot(0)).is_false()
	assert_object(_weapon.weapon).is_same(SWORD)
	assert_object(_off_hand.shield).is_same(SHIELD)
	assert_object(_inventory.get_slot(0).item).is_same(HALBERD)

	_inventory.remove_from_slot(1)
	assert_bool(_equipment.equip_from_slot(0)).is_true()
	assert_object(_weapon.weapon).is_same(HALBERD)
	assert_object(_off_hand.shield).is_null()
	assert_object(_inventory.get_slot(0).item).is_same(SWORD)
	assert_object(_inventory.get_slot(1).item).is_same(SHIELD)


func test_unequip_to_a_cell() -> void:
	_equipment.equip(VEST)
	assert_object(_equipment.unequip_to(EquipmentComponent.Slot.BODY, 4)).is_same(VEST)
	assert_object(_inventory.get_slot(4).item).is_same(VEST)
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.BODY)).is_null()


func test_unequip_onto_a_fitting_item_swaps() -> void:
	var other := CAP.duplicate() as EquipmentData
	other.id = &"other_cap"
	_equipment.equip(CAP)
	_inventory.add_item_at(2, other)
	_equipment.unequip_to(EquipmentComponent.Slot.HEAD, 2)
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.HEAD)).is_same(other)
	assert_object(_inventory.get_slot(2).item).is_same(CAP)


func test_off_hand_is_the_off_hand_component() -> void:
	assert_object(_equipment.off_hand).is_same(_off_hand)
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.OFF_HAND)).is_null()
	_inventory.add_item(SHIELD)
	var changes: Array = []
	_equipment.equipment_changed.connect(
		func(slot: int, item: ItemData) -> void: changes.append([slot, item])
	)
	assert_bool(_equipment.equip(SHIELD)).is_true()
	assert_object(_off_hand.shield).is_same(SHIELD)
	assert_int(_inventory.count_of(SHIELD)).is_equal(0)
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.OFF_HAND)).is_same(SHIELD)
	assert_bool(_equipment.is_equipped(SHIELD)).is_true()
	assert_float(_equipment.get_equipped_weight()).is_equal_approx(SHIELD.weight, 0.001)
	assert_array(changes).contains_exactly([[EquipmentComponent.Slot.OFF_HAND, SHIELD]])


func test_swapping_shields_goes_straight_to_the_new_one() -> void:
	var other := SHIELD.duplicate() as ShieldData
	other.id = &"other_shield"
	_equipment.equip(SHIELD)
	_inventory.add_item(other)
	var seen: Array = []
	_off_hand.shield_changed.connect(func(s: ShieldData) -> void: seen.append(s))
	_equipment.equip(other)
	assert_object(_off_hand.shield).is_same(other)
	assert_int(_inventory.count_of(SHIELD)).is_equal(1)
	assert_int(_inventory.count_of(other)).is_equal(0)
	assert_array(seen).contains_exactly([other])


func test_unequip_shield_empties_the_off_hand() -> void:
	var ability := CountingAbility.new()
	var shield := SHIELD.duplicate() as ShieldData
	shield.abilities = [ability]
	_equipment.equip(shield)
	var changes: Array = []
	_equipment.equipment_changed.connect(
		func(slot: int, item: ItemData) -> void: changes.append([slot, item])
	)
	assert_object(_equipment.unequip(EquipmentComponent.Slot.OFF_HAND)).is_same(shield)
	assert_object(_off_hand.shield).is_null()
	assert_int(_inventory.count_of(shield)).is_equal(1)
	assert_int(ability.equipped).is_equal(1)
	assert_int(ability.unequipped).is_equal(1)
	assert_array(changes).contains_exactly([[EquipmentComponent.Slot.OFF_HAND, null]])


func test_shield_set_directly_is_reported() -> void:
	var changes: Array = []
	_equipment.equipment_changed.connect(
		func(slot: int, item: ItemData) -> void: changes.append([slot, item])
	)
	_off_hand.equip(SHIELD)
	assert_array(changes).contains_exactly([[EquipmentComponent.Slot.OFF_HAND, SHIELD]])
	assert_object(_equipment.get_equipped(EquipmentComponent.Slot.OFF_HAND)).is_same(SHIELD)


func test_shield_from_a_cell_swaps_into_that_cell() -> void:
	var other := SHIELD.duplicate() as ShieldData
	other.id = &"other_shield"
	_equipment.equip(SHIELD)
	_inventory.add_item_at(6, other)
	assert_bool(_equipment.equip_from_slot(6)).is_true()
	assert_object(_off_hand.shield).is_same(other)
	assert_object(_inventory.get_slot(6).item).is_same(SHIELD)


func test_without_off_hand_component_off_hand_takes_equipment_data() -> void:
	var root := Node.new()
	add_child(root)
	var equipment := EquipmentComponent.new()
	root.add_child(equipment)
	var buckler := CAP.duplicate() as EquipmentData
	buckler.id = &"buckler"
	buckler.slot = EquipmentComponent.Slot.OFF_HAND
	assert_object(equipment.off_hand).is_null()
	assert_bool(equipment.equip(SHIELD)).is_false()
	assert_bool(equipment.equip(buckler)).is_true()
	assert_object(equipment.get_equipped(EquipmentComponent.Slot.OFF_HAND)).is_same(buckler)
	# With an OffHandComponent, EquipmentData no longer fits the off hand.
	assert_bool(_equipment.equip(buckler)).is_false()
	root.free()
