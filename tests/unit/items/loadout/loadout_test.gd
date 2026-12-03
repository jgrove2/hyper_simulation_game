extends GdUnitTestSuite
## Loadout: items go through the bag onto the body; the Resource is not changed.

const PLAYER := preload("res://entities/characters/player/player.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const DAGGER := preload("res://items/weapons/generic_dagger.tres")
const VEST := preload("res://items/equipment/leather_vest.tres")
const BREAD := preload("res://items/consumables/bread.tres")

var _creature: VoidCreature
var _bag: InventoryComponent
var _worn: EquipmentComponent


func before_test() -> void:
	_creature = auto_free(PLAYER.instantiate())
	add_child(_creature)
	_bag = _creature.get_node("InventoryComponent")
	_worn = _creature.get_node("EquipmentComponent")


func _loadout(items: Array[ItemData]) -> Loadout:
	var loadout := Loadout.new()
	loadout.equipped = items
	return loadout


func test_equips_everything_and_leaves_the_bag_empty() -> void:
	_loadout([SWORD, VEST]).apply(_bag, _worn)
	assert_object(_worn.get_equipped(EquipmentComponent.Slot.MAIN_HAND)).is_same(SWORD)
	assert_object(_worn.get_equipped(EquipmentComponent.Slot.BODY)).is_same(VEST)
	assert_bool(_bag.is_empty()).is_true()
	assert_float(_creature.hurtbox.armor).is_equal(VEST.armor)


func test_weapon_starts_holstered_unless_start_drawn() -> void:
	var loadout := _loadout([SWORD])
	loadout.apply(_bag, _worn)
	assert_bool(_creature.weapon_visual.drawn).is_false()
	loadout.start_drawn = true
	loadout.apply(_bag, _worn)
	assert_bool(_creature.weapon_visual.drawn).is_true()
	assert_bool(_creature.weapon_visual.is_ready_to_attack()).is_true()


func test_bag_entries_and_replaced_items_are_carried() -> void:
	var loadout := _loadout([SWORD, DAGGER])
	var entry := LoadoutEntry.new()
	entry.item = BREAD
	entry.count = 3
	loadout.bag = [entry]
	loadout.apply(_bag, _worn)
	assert_object(_creature.weapon.weapon).is_same(DAGGER)
	assert_int(_bag.count_of(SWORD)).is_equal(1)
	assert_int(_bag.count_of(BREAD)).is_equal(3)
	# Two creatures can share it: applying changes only the components.
	assert_int(loadout.equipped.size()).is_equal(2)
	assert_int(entry.count).is_equal(3)


func test_items_that_cannot_be_worn_are_skipped() -> void:
	_loadout([BREAD, VEST]).apply(_bag, _worn)
	assert_bool(_bag.is_empty()).is_true()
	assert_object(_worn.get_equipped(EquipmentComponent.Slot.BODY)).is_same(VEST)
