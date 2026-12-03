extends GdUnitTestSuite
## Spawner: builds characters from CharacterData where it stands.

const BRUTE := preload("res://entities/characters/void_npc/configs/brute_sword.tres")
const WOLF := preload("res://entities/characters/wolf/wolf.tres")


func test_spawner_places_an_npc_made_from_the_profile() -> void:
	var spawner := Spawner.new()
	spawner.character_data = BRUTE
	spawner.position = Vector3(3, 0, 4)
	add_child(auto_free(spawner))
	var npc := spawner.get_creature() as Character
	assert_object(npc).is_not_null()
	assert_object(npc.get_parent()).is_same(spawner)
	assert_vector(npc.global_position).is_equal(Vector3(3, 0, 4))
	assert_float(npc.health.max_health).is_equal(BRUTE.body.max_health)
	assert_str(npc.get_display_name()).is_equal("Void Brute")
	(npc.controller as NpcController).tick(0.016)
	assert_vector((npc.controller as NpcController).home_position).is_equal(Vector3(3, 0, 4))


func test_spawner_sets_facing_and_can_wait_to_be_called() -> void:
	var spawner := Spawner.new()
	spawner.character_data = WOLF
	spawner.facing = FacingComponent.Direction.EAST
	spawner.spawn_on_ready = false
	add_child(auto_free(spawner))
	assert_object(spawner.get_creature()).is_null()
	var wolf := spawner.spawn()
	assert_object(wolf).is_not_instanceof(Character)
	assert_bool(wolf.is_in_group(&"animal")).is_true()
	assert_object(wolf.controller).is_null()
	assert_int(wolf.facing.facing).is_equal(FacingComponent.Direction.EAST)
	assert_array(spawner.spawned_creatures).contains_exactly([wolf])


func test_spawner_without_data_spawns_nothing() -> void:
	var spawner := Spawner.new()
	add_child(auto_free(spawner))
	assert_object(spawner.get_creature()).is_null()
