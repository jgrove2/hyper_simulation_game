extends GdUnitTestSuite
## DropOnDeathComponent on the real NPC: on death the weapon falls to the
## ground as an ItemPickup, worn items go into the bag, and the corpse's
## LootableComponent opens.

const NPC := preload("res://entities/characters/character.tscn")
const BRUTE := preload("res://entities/characters/void_npc/configs/brute_sword.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const VEST := preload("res://items/equipment/leather_vest.tres")
const CAP := preload("res://items/equipment/leather_cap.tres")
const POTION := preload("res://items/consumables/health_potion.tres")
const BREAD := preload("res://items/consumables/bread.tres")
const SHIELD := preload("res://items/shields/wooden_shield.tres")

var _world: Node3D
var _npc: Character


func before_test() -> void:
	_world = Node3D.new()
	add_child(_world)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	_world.add_child(ground)
	_npc = NPC.instantiate() as Character
	_npc.character_data = BRUTE
	_world.add_child(_npc)
	_npc.controller = null


func after_test() -> void:
	_world.free()


func _pickups() -> Array[ItemPickup]:
	var found: Array[ItemPickup] = []
	for node in get_tree().get_nodes_in_group(&"item_pickup"):
		if node is ItemPickup and _world.is_ancestor_of(node):
			found.append(node)
	return found


func _kill_and_wait() -> void:
	_npc.health.take_damage(10000.0)
	await get_tree().process_frame


func test_npc_has_the_corpse_components() -> void:
	var drop := _npc.get_node("DropOnDeathComponent") as DropOnDeathComponent
	assert_object(drop.health).is_same(_npc.health)
	assert_object(drop.equipment).is_same(_npc.equipment)
	assert_object(drop.inventory).is_same(_npc.inventory)
	assert_object(drop.weapon_visual).is_same(_npc.weapon_visual)
	var lootable := _npc.get_node("LootableComponent") as LootableComponent
	assert_object(lootable.inventory).is_same(_npc.inventory)
	assert_str(lootable.get_display_name()).is_equal("Void Brute")
	assert_bool(lootable.is_lootable()).is_false()


func test_brute_carries_starter_loot() -> void:
	assert_int(_npc.inventory.count_of(POTION)).is_equal(2)
	assert_int(_npc.inventory.count_of(BREAD)).is_equal(1)


func test_drawn_weapon_falls_from_the_hand() -> void:
	_npc.weapon_visual.draw(false)
	var hand := _npc.weapon_visual.get_weapon_nodes()
	assert_array(hand).is_not_empty()
	var dropped: Array = []
	(_npc.get_node("DropOnDeathComponent") as DropOnDeathComponent).dropped.connect(
		func(p: Array[ItemPickup]) -> void: dropped.append_array(p)
	)
	await _kill_and_wait()
	var pickups := _pickups()
	assert_int(pickups.size()).is_equal(1)
	assert_object(pickups[0].item).is_same(SWORD)
	assert_array(dropped).contains_exactly(pickups)
	# Starts near the body, about hand height, and falls from there.
	var offset := pickups[0].global_position - _npc.global_position
	assert_float(Vector2(offset.x, offset.z).length()).is_less(1.0)
	assert_float(offset.y).is_greater(0.3)
	# Gone from the hand and not in the bag either.
	assert_object(_npc.weapon.weapon).is_null()
	assert_int(_npc.inventory.count_of(SWORD)).is_equal(0)


func test_holstered_weapon_goes_into_the_bag() -> void:
	assert_bool(_npc.weapon_visual.drawn).is_false()
	await _kill_and_wait()
	assert_array(_pickups()).is_empty()
	assert_int(_npc.inventory.count_of(SWORD)).is_equal(1)


func test_worn_items_go_into_the_bag_and_corpse_opens() -> void:
	assert_object(_npc.equipment.get_equipped(EquipmentComponent.Slot.BODY)).is_same(VEST)
	await _kill_and_wait()
	for slot in EquipmentComponent.Slot.values():
		assert_object(_npc.equipment.get_equipped(slot)).is_null()
	assert_int(_npc.inventory.count_of(VEST)).is_equal(1)
	assert_int(_npc.inventory.count_of(CAP)).is_equal(1)
	assert_int(_npc.inventory.count_of(POTION)).is_equal(2)
	var lootable := _npc.get_node("LootableComponent") as LootableComponent
	assert_bool(lootable.is_lootable()).is_true()
	assert_bool(lootable.is_empty()).is_false()


func test_shield_drops_with_the_weapon() -> void:
	_npc.inventory.add_item(SHIELD)
	_npc.equipment.equip(SHIELD)
	_npc.weapon_visual.draw(false)
	await _kill_and_wait()
	var items: Array = _pickups().map(func(p: ItemPickup) -> ItemData: return p.item)
	assert_array(items).contains_exactly_in_any_order([SWORD, SHIELD])
	assert_int(_npc.inventory.count_of(SHIELD)).is_equal(0)


func test_fists_drop_nothing() -> void:
	_npc.equipment.unequip(EquipmentComponent.Slot.MAIN_HAND)
	await _kill_and_wait()
	assert_array(_pickups()).is_empty()
	assert_int(_npc.inventory.count_of(SWORD)).is_equal(1)


func test_dropped_weapon_ignores_the_corpse_and_lands() -> void:
	_npc.weapon_visual.draw(false)
	await _kill_and_wait()
	var pickup := _pickups()[0]
	for i in 480:
		await get_tree().physics_frame
		if pickup.is_settled():
			break
	assert_bool(pickup.is_settled()).is_true()


func test_stowed_shield_goes_into_the_bag() -> void:
	_npc.inventory.add_item(SHIELD)
	_npc.equipment.equip(SHIELD)
	await _kill_and_wait()
	assert_array(_pickups()).is_empty()
	assert_int(_npc.inventory.count_of(SHIELD)).is_equal(1)


func test_ground_drop_preserves_extra_copy_in_bag() -> void:
	_npc.inventory.add_item(SWORD)
	_npc.weapon_visual.draw(false)
	await _kill_and_wait()
	assert_int(_npc.inventory.count_of(SWORD)).is_equal(1)
	assert_int(_pickups().size()).is_equal(1)
