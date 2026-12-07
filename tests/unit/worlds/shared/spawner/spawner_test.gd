extends GdUnitTestSuite
## Spawner: makes creatures from the placeholders under it (or from
## CharacterData), as many as its limits allow, when and where it says.

const SWORDSMAN := preload("res://tests/fixtures/void_swordsman.tres")
const WOLF := preload("res://entities/characters/wolf/wolf.tres")
const VOID_NPC := preload("res://entities/characters/void_npc/void_npc.tscn")
const WOLF_SCENE := preload("res://entities/creatures/wolf/wolf.tscn")
const SWORDSMAN_SCENE := preload("res://tests/fixtures/void_swordsman.tscn")
const SPAWNER_SCENE := preload("res://worlds/shared/spawner/spawner.tscn")


## A spawner that waits for start(), with [param placeholders] under it.
func _spawner(placeholders: Array[Node] = []) -> Spawner:
	var spawner := Spawner.new()
	spawner.spawn_on_ready = false
	spawner.rng.seed = 7
	for placeholder in placeholders:
		spawner.add_child(placeholder)
	return spawner


func _swordsman_placeholder() -> Character:
	var npc := VOID_NPC.instantiate() as Character
	npc.character_data = SWORDSMAN
	return npc


func _kill(creature: Creature) -> void:
	creature.health.take_damage(creature.health.max_health * 10.0)


# --- From data (the old way) ---


func test_spawner_places_an_npc_made_from_the_profile() -> void:
	var spawner := Spawner.new()
	spawner.character_data = SWORDSMAN
	spawner.position = Vector3(3, 0, 4)
	add_child(auto_free(spawner))
	var npc := spawner.get_creature() as Character
	assert_object(npc).is_not_null()
	assert_object(npc.get_parent()).is_same(spawner)
	assert_vector(npc.global_position).is_equal(Vector3(3, 0, 4))
	assert_float(npc.health.max_health).is_equal(SWORDSMAN.body.max_health)
	assert_str(npc.get_display_name()).is_equal("Test Swordsman")
	(npc.controller as NpcController).tick(0.016)
	assert_vector((npc.controller as NpcController).home_position).is_equal(Vector3(3, 0, 4))


func test_spawner_sets_facing_and_can_wait_to_be_called() -> void:
	var spawner := _spawner()
	spawner.character_data = WOLF
	spawner.facing = FacingComponent.Direction.EAST
	add_child(auto_free(spawner))
	assert_object(spawner.get_creature()).is_null()
	var wolf := spawner.spawn()
	assert_object(wolf).is_not_instanceof(Character)
	assert_bool(wolf.is_in_group(&"animal")).is_true()
	var brain := wolf.controller as WolfController
	assert_object(brain).is_not_null()
	assert_vector(brain.home_position).is_equal(wolf.global_position)
	assert_int(wolf.facing.facing).is_equal(FacingComponent.Direction.EAST)
	assert_array(spawner.spawned_creatures).contains_exactly([wolf])


func test_spawner_without_anything_to_spawn_spawns_nothing() -> void:
	var spawner := Spawner.new()
	add_child(auto_free(spawner))
	assert_object(spawner.get_creature()).is_null()
	assert_int(spawner.get_pending_count()).is_equal(0)


# --- Placeholders ---


func test_placeholders_become_templates_and_leave_the_tree() -> void:
	var placeholder := _swordsman_placeholder()
	var spawner := _spawner([placeholder])
	add_child(auto_free(spawner))
	assert_bool(is_instance_valid(placeholder)).is_false()
	assert_int(spawner.get_template_count()).is_equal(1)
	assert_int(spawner.get_child_count()).is_equal(0)


func test_a_spawned_copy_keeps_the_placeholders_settings() -> void:
	var spawner := _spawner([_swordsman_placeholder()])
	add_child(auto_free(spawner))
	spawner.start()
	var npc := spawner.get_creature() as Character
	assert_object(npc).is_not_null()
	assert_object(npc.get_parent()).is_same(spawner)
	assert_object(npc.character_data).is_same(SWORDSMAN)
	assert_str(npc.get_display_name()).is_equal("Test Swordsman")
	assert_object(npc.controller).is_instanceof(NpcController)
	assert_str(String(npc.equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND).id)).is_equal(
		"generic_sword"
	)


func test_a_wolf_placeholder_spawns_wolves() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	spawner.max_alive = 2
	add_child(auto_free(spawner))
	spawner.start()
	assert_int(spawner.get_alive().size()).is_equal(2)
	for wolf in spawner.spawned_creatures:
		assert_bool(wolf.is_in_group(&"animal")).is_true()
		assert_float(wolf.health.max_health).is_equal(90.0)


func test_placeholders_and_data_are_both_templates() -> void:
	var spawner := _spawner([_swordsman_placeholder()])
	spawner.character_data = WOLF
	add_child(auto_free(spawner))
	assert_int(spawner.get_template_count()).is_equal(2)


# --- Count ---


func test_starts_with_max_alive_at_once() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	spawner.max_alive = 3
	add_child(auto_free(spawner))
	spawner.start()
	assert_int(spawner.spawned_creatures.size()).is_equal(3)
	spawner.start()
	assert_int(spawner.spawned_creatures.size()).is_equal(3)


func test_max_spawned_caps_the_first_batch() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	spawner.max_alive = 3
	spawner.max_spawned = 2
	add_child(auto_free(spawner))
	spawner.start()
	assert_int(spawner.spawned_creatures.size()).is_equal(2)
	assert_int(spawner.get_pending_count()).is_equal(0)


func test_without_respawn_a_death_brings_no_one() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	add_child(auto_free(spawner))
	spawner.start()
	_kill(spawner.get_creature())
	spawner.tick(10.0)
	assert_int(spawner.spawned_creatures.size()).is_equal(1)
	assert_int(spawner.get_alive().size()).is_equal(0)


func test_a_death_brings_a_replacement_after_the_delay() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	spawner.respawn_on_death = true
	spawner.spawn_delay = 2.0
	add_child(auto_free(spawner))
	spawner.start()
	var first := spawner.get_creature()
	_kill(first)
	assert_int(spawner.get_pending_count()).is_equal(1)
	spawner.tick(1.5)
	assert_object(spawner.get_creature()).is_same(first)
	spawner.tick(0.6)
	assert_object(spawner.get_creature()).is_not_same(first)
	assert_int(spawner.get_alive().size()).is_equal(1)
	# The corpse stays and no longer counts.
	assert_bool(is_instance_valid(first)).is_true()


func test_with_no_delay_the_replacement_comes_at_once() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	spawner.respawn_on_death = true
	add_child(auto_free(spawner))
	spawner.start()
	_kill(spawner.get_creature())
	assert_int(spawner.get_alive().size()).is_equal(1)
	assert_int(spawner.spawned_creatures.size()).is_equal(2)


func test_respawns_stop_at_max_spawned() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	spawner.respawn_on_death = true
	spawner.max_spawned = 2
	add_child(auto_free(spawner))
	spawner.start()
	_kill(spawner.get_creature())
	_kill(spawner.get_creature())
	spawner.tick(1.0)
	assert_int(spawner.spawned_creatures.size()).is_equal(2)
	assert_int(spawner.get_alive().size()).is_equal(0)
	assert_int(spawner.get_pending_count()).is_equal(0)


func test_unlimited_spawns_keep_coming() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	spawner.respawn_on_death = true
	add_child(auto_free(spawner))
	spawner.start()
	for i in 5:
		_kill(spawner.get_creature())
	assert_int(spawner.spawned_creatures.size()).is_equal(6)
	assert_int(spawner.get_alive().size()).is_equal(1)


# --- Timing ---


func test_stagger_spaces_the_first_batch_by_the_delay() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	spawner.max_alive = 3
	spawner.spawn_delay = 1.0
	spawner.stagger_initial = true
	add_child(auto_free(spawner))
	spawner.start()
	assert_int(spawner.spawned_creatures.size()).is_equal(1)
	spawner.tick(1.0)
	assert_int(spawner.spawned_creatures.size()).is_equal(2)
	spawner.tick(1.0)
	assert_int(spawner.spawned_creatures.size()).is_equal(3)


func test_spawn_on_ready_starts_by_itself() -> void:
	var spawner := Spawner.new()
	spawner.add_child(WOLF_SCENE.instantiate())
	spawner.max_alive = 2
	add_child(auto_free(spawner))
	assert_int(spawner.spawned_creatures.size()).is_equal(2)


# --- Choice ---


func test_in_order_cycles_through_the_templates() -> void:
	var spawner := _spawner([_swordsman_placeholder(), WOLF_SCENE.instantiate()])
	spawner.max_alive = 4
	add_child(auto_free(spawner))
	spawner.start()
	var kinds: Array[bool] = []
	for creature in spawner.spawned_creatures:
		kinds.append(creature is Character)
	assert_array(kinds).is_equal([true, false, true, false])


func test_random_follows_the_weights() -> void:
	var wolf := WOLF_SCENE.instantiate()
	wolf.set_meta(Spawner.WEIGHT_META, 0.0)
	var spawner := _spawner([_swordsman_placeholder(), wolf])
	spawner.order = Spawner.Order.RANDOM
	spawner.max_alive = 6
	add_child(auto_free(spawner))
	spawner.start()
	for creature in spawner.spawned_creatures:
		assert_object(creature).is_instanceof(Character)


func test_random_picks_every_kind_in_time() -> void:
	var spawner := _spawner([_swordsman_placeholder(), WOLF_SCENE.instantiate()])
	spawner.order = Spawner.Order.RANDOM
	spawner.max_alive = 12
	add_child(auto_free(spawner))
	spawner.start()
	var characters := 0
	for creature in spawner.spawned_creatures:
		if creature is Character:
			characters += 1
	assert_int(characters).is_between(1, 11)


# --- Placement ---


func test_spread_keeps_spawns_inside_the_radius_and_apart() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	spawner.position = Vector3(5, 0, -2)
	spawner.max_alive = 4
	spawner.spread_radius = 4.0
	spawner.min_separation = 1.0
	add_child(auto_free(spawner))
	spawner.start()
	var creatures := spawner.spawned_creatures
	for creature in creatures:
		var offset := creature.global_position - spawner.global_position
		assert_float(offset.length()).is_less_equal(4.0)
		assert_float(offset.y).is_equal(0.0)
	for a in creatures.size():
		for b in range(a + 1, creatures.size()):
			var gap := creatures[a].global_position.distance_to(creatures[b].global_position)
			assert_float(gap).is_greater_equal(1.0)


func test_no_spread_puts_everyone_on_the_marker() -> void:
	var spawner := _spawner([WOLF_SCENE.instantiate()])
	spawner.position = Vector3(1, 0, 1)
	spawner.max_alive = 2
	add_child(auto_free(spawner))
	spawner.start()
	for creature in spawner.spawned_creatures:
		assert_vector(creature.global_position).is_equal(Vector3(1, 0, 1))


# --- The drop-in scene ---


func test_spawner_scene_spawns_the_scenes_dropped_under_it() -> void:
	var spawner := SPAWNER_SCENE.instantiate() as Spawner
	spawner.add_child(SWORDSMAN_SCENE.instantiate())
	spawner.add_child(WOLF_SCENE.instantiate())
	spawner.max_alive = 2
	add_child(auto_free(spawner))
	assert_int(spawner.get_template_count()).is_equal(2)
	var swordsman := spawner.spawned_creatures[0] as Character
	assert_str(swordsman.get_display_name()).is_equal("Test Swordsman")
	assert_bool(spawner.spawned_creatures[1].is_in_group(&"animal")).is_true()


func test_editor_preview_is_gone_in_game() -> void:
	var spawner := SPAWNER_SCENE.instantiate() as Spawner
	add_child(auto_free(spawner))
	await await_idle_frame()
	assert_object(spawner.get_node_or_null("EditorPreview")).is_null()


func test_preview_counts_what_is_under_the_spawner() -> void:
	var spawner := _spawner([SWORDSMAN_SCENE.instantiate(), WOLF_SCENE.instantiate()])
	assert_int(SpawnerPreview.count_templates(spawner)).is_equal(2)
	spawner.character_data = WOLF
	assert_int(SpawnerPreview.count_templates(spawner)).is_equal(3)
	var empty: Spawner = auto_free(Spawner.new())
	assert_int(SpawnerPreview.count_templates(empty)).is_equal(0)
	spawner.free()


func test_preview_describes_the_rules() -> void:
	var spawner := _spawner([SWORDSMAN_SCENE.instantiate(), WOLF_SCENE.instantiate()])
	spawner.name = "Camp"
	spawner.max_alive = 2
	spawner.max_spawned = 6
	spawner.respawn_on_death = true
	spawner.spawn_delay = 10.0
	spawner.order = Spawner.Order.RANDOM
	assert_str(SpawnerPreview.describe(spawner)).is_equal(
		"Camp\n2 at a time · 6 in all · respawn 10s · random"
	)
	spawner.free()
