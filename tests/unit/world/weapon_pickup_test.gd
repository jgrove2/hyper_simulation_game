extends GdUnitTestSuite

const PICKUP := preload("res://world/pickups/weapon_pickup.tscn")
const HUMAN := preload("res://entities/human/human.tscn")
const SWORD := preload("res://items/weapons/generic_sword.tres")


func test_give_to_equips_and_removes_pickup() -> void:
	var pickup := PICKUP.instantiate() as WeaponPickup
	pickup.weapon = SWORD
	add_child(pickup)
	var human := HUMAN.instantiate() as Human
	add_child(human)
	var got: Array = []
	pickup.picked_up.connect(func(by: Human, w: WeaponData) -> void: got.append([by, w]))
	assert_bool(pickup.give_to(human)).is_true()
	assert_object(human.weapon.weapon).is_same(SWORD)
	assert_int(got.size()).is_equal(1)
	assert_bool(pickup.is_queued_for_deletion()).is_true()
	human.free()
	pickup.free()


func test_dead_human_cannot_pick_up() -> void:
	var pickup := PICKUP.instantiate() as WeaponPickup
	pickup.weapon = SWORD
	add_child(pickup)
	var human := HUMAN.instantiate() as Human
	add_child(human)
	human.health.take_damage(10000.0)
	assert_bool(pickup.give_to(human)).is_false()
	assert_object(human.weapon.weapon).is_null()
	human.free()
	pickup.free()


func test_label_shows_weapon_name() -> void:
	var pickup := PICKUP.instantiate() as WeaponPickup
	pickup.weapon = SWORD
	add_child(pickup)
	assert_str((pickup.get_node("Label") as Label3D).text).is_equal("Sword")
	pickup.free()
