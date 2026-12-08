extends GdUnitTestSuite
## Loads the real Game scene with the zoo world and checks its wiring.

const GAME := "res://game/game.tscn"
const ZOO_MAP := preload("res://worlds/maps/game_zoo.tres")


func before_test() -> void:
	SceneRouter.navigation_enabled = false


func after_test() -> void:
	SceneRouter.navigation_enabled = true
	SceneRouter.current_map = null
	get_tree().paused = false


func test_zoo_map_points_at_existing_world() -> void:
	assert_bool(ResourceLoader.exists(ZOO_MAP.scene_path)).is_true()
	var world: Node = auto_free((load(ZOO_MAP.scene_path) as PackedScene).instantiate())
	assert_object(world).is_instanceof(World)


func test_zoo_world_holds_spawners_not_characters() -> void:
	var world: Node = auto_free((load(ZOO_MAP.scene_path) as PackedScene).instantiate())
	# Not in the tree yet: the only bodies are the spawners' placeholders.
	var bodies := world.find_children("*", "CharacterBody3D", true, false)
	assert_int(bodies.size()).is_equal(4)
	for body in bodies:
		assert_object(body.get_parent()).is_instanceof(Spawner)
	assert_object(world.get_node_or_null("%PlayerSpawn")).is_not_null()
	assert_object(world.get_node_or_null("%VoidBruteSpawner")).is_null()
	assert_object(world.get_node_or_null("%WolfSpawner")).is_instanceof(Spawner)
	assert_object(world.get_node_or_null("%DeerSpawner")).is_instanceof(Spawner)
	assert_object(world.get_node_or_null("%VoidPackSpawner")).is_instanceof(Spawner)
	assert_object(world.get_node_or_null("%FemaleDummySpawner")).is_instanceof(Spawner)


func test_game_loads_the_router_map() -> void:
	SceneRouter.current_map = ZOO_MAP
	var runner := scene_runner(GAME)
	var game := runner.scene() as Game
	assert_str(game.world.scene_file_path).is_equal(ZOO_MAP.scene_path)


func test_game_wiring() -> void:
	var runner := scene_runner(GAME)
	var game := runner.scene() as Game
	assert_object(game.world).is_instanceof(World)
	assert_object(game.player).is_instanceof(Character)
	assert_object(game.player.get_parent()).is_same(game)
	assert_object(game.camera_rig.camera).is_instanceof(Camera3D)
	assert_object((game.player.controller as PlayerController).camera_rig).is_same(game.camera_rig)
	assert_object(game.death_screen.pause_menu).is_same(game.pause_menu)
	assert_object(game.death_screen.health).is_same(game.player.health)
	assert_object(game.inventory_screen.drop_parent).is_same(game.world)
	assert_bool(game.pause_menu.is_open()).is_false()
	assert_str(game.help_label.text).contains(game.world.hint)
	# The spawners made the wolves, deer, soldier and dummy inside the world.
	var spawners := game.world.get_spawners()
	assert_int(spawners.size()).is_equal(4)
	for spawner in spawners:
		assert_object(spawner.get_creature()).is_not_null()
		# The placeholders are gone; only what it spawned is under it.
		var bodies := spawner.find_children("*", "CharacterBody3D", false, false)
		assert_int(bodies.size()).is_equal(spawner.spawned_creatures.size())
		assert_str(spawner.scene_file_path).is_equal("res://worlds/shared/spawner/spawner.tscn")
	var world := game.world
	assert_int((world.get_node("%WolfSpawner") as Spawner).get_alive().size()).is_equal(3)
	assert_int((world.get_node("%DeerSpawner") as Spawner).get_alive().size()).is_equal(2)
	assert_int((world.get_node("%FemaleDummySpawner") as Spawner).get_alive().size()).is_equal(1)
	assert_int(get_tree().get_nodes_in_group(&"player").size()).is_equal(1)


func test_void_camp_only_spawns_soldiers() -> void:
	var game := scene_runner(GAME).scene() as Game
	var camp := game.world.get_node("%VoidPackSpawner") as Spawner
	assert_object(game.world.get_node_or_null("%VoidBruteSpawner")).is_null()
	assert_int(camp.get_template_count()).is_equal(1)
	assert_int(camp.get_alive().size()).is_equal(1)
	assert_int(camp.get_pending_count()).is_equal(0)
	var soldier := camp.get_creature() as Character
	assert_str(soldier.get_display_name()).is_equal("Void Soldier")
	soldier.health.take_damage(10000.0)
	camp.tick(camp.spawn_delay)
	var replacement := camp.get_creature() as Character
	assert_object(replacement).is_not_same(soldier)
	assert_str(replacement.get_display_name()).is_equal("Void Soldier")


func test_deer_flees_the_player_and_resumes_grazing() -> void:
	var game := scene_runner(GAME).scene() as Game
	var deer := (game.world.get_node("%DeerSpawner") as Spawner).get_creature()
	var brain := deer.controller as SkittishAnimalController
	var states := SkittishAnimalController.State
	var origin := deer.global_position
	assert_object(deer.visual.get_simulation_skeleton()).is_instanceof(Skeleton3D)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_int(brain.state).is_equal(states.GRAZING)
	assert_str(String(deer.visual.state)).is_equal("graze")

	game.player.global_position = origin + Vector3(-2.0, 0.0, 0.0)
	for frame in 60:
		await get_tree().physics_frame
	assert_int(brain.state).is_equal(states.FLEEING)
	assert_float(deer.global_position.distance_to(game.player.global_position)).is_greater(3.0)
	assert_str(String(deer.visual.state)).is_equal("gallop")
	assert_bool(brain.is_attack_held()).is_false()

	brain.alert_time = 0.1
	game.player.global_position = game.world.player_spawn.global_position
	for frame in 15:
		await get_tree().physics_frame
	assert_int(brain.state).is_equal(states.GRAZING)
	assert_str(String(deer.visual.state)).is_equal("graze")


func test_wolf_warns_chases_bites_and_returns_home() -> void:
	var game := scene_runner(GAME).scene() as Game
	var pack := game.world.get_node("%WolfSpawner") as Spawner
	var wolf := pack.get_creature()
	var brain := wolf.controller as WolfController
	for other in pack.get_alive():
		if other != wolf:
			other.queue_free()
	var home := pack.global_position
	brain.home_position = home
	wolf.global_position = home
	var health_before := game.player.health.current_health
	game.player.global_position = home + Vector3(0, 0, 3)
	var saw_alert := false
	var saw_gallop := false
	var saw_bite := false
	for frame in 240:
		await get_tree().physics_frame
		saw_alert = saw_alert or brain.state == WolfController.State.ALERT
		saw_gallop = saw_gallop or wolf.visual.state == &"gallop"
		saw_bite = saw_bite or wolf.visual.state == &"attack"
		if game.player.health.current_health < health_before:
			break
	assert_bool(saw_alert).is_true()
	assert_bool(saw_gallop).is_true()
	assert_bool(saw_bite).is_true()
	assert_float(game.player.health.current_health).is_less(health_before)

	game.player.global_position = game.world.player_spawn.global_position
	for frame in 300:
		await get_tree().physics_frame
		if brain.state == WolfController.State.IDLE:
			break
	assert_int(brain.state).is_equal(WolfController.State.IDLE)
	assert_float(wolf.global_position.distance_to(home)).is_less(0.7)


func test_swapping_worlds_keeps_the_player() -> void:
	var runner := scene_runner(GAME)
	var game := runner.scene() as Game
	var player := game.player
	var old_world := game.world
	player.health.take_damage(5.0)
	game.load_world(load(ZOO_MAP.scene_path))
	await runner.simulate_frames(1)
	assert_bool(is_instance_valid(old_world)).is_false()
	assert_object(game.world).is_not_same(old_world)
	assert_object(game.player).is_same(player)
	assert_float(player.health.current_health).is_less(player.health.max_health)
	assert_vector(player.global_position).is_equal_approx(
		game.world.player_spawn.global_position, Vector3.ONE * 0.01
	)
	assert_object(game.inventory_screen.drop_parent).is_same(game.world)


func test_pause_in_zoo() -> void:
	var runner := scene_runner(GAME)
	var pause := (runner.scene() as Game).pause_menu
	pause.open()
	assert_bool(get_tree().paused).is_true()
	pause.close()
	assert_bool(get_tree().paused).is_false()


func test_zoo_grass_respects_ground_surfaces_and_blockers() -> void:
	var runner := scene_runner(GAME)
	var zoo := runner.scene() as Game
	var grass := zoo.world.get_node("Grass") as GrassField
	assert_vector(grass.size).is_equal(Vector2(132, 132))
	assert_float(grass.get_density_at(Vector3(20, 0, 20))).is_greater(0.0)
	# The training ground, every arena and the crates are bare.
	assert_float(grass.get_density_at(Vector3(0, 0, 0))).is_equal(0.0)
	assert_float(grass.get_density_at(Vector3(9, 0, 0))).is_equal(0.0)
	for arena: Arena in zoo.world.get_node("Arenas").get_children():
		assert_float(grass.get_density_at(arena.global_position)).is_equal(0.0)
	var crate := zoo.world.get_node("Props/Crate1") as Node3D
	assert_float(grass.get_density_at(crate.global_position)).is_equal(0.0)


func test_zoo_is_a_ring_of_twelve_arenas_round_the_training_ground() -> void:
	var world: Node = auto_free((load(ZOO_MAP.scene_path) as PackedScene).instantiate())
	var arenas := world.get_node("Arenas").get_children()
	assert_int(arenas.size()).is_equal(12)
	var centre := world.get_node("TrainingGround") as Arena
	for arena: Arena in arenas:
		assert_float((arena.position * Vector3(1, 0, 1)).length()).is_equal_approx(42.0, 0.01)
		assert_str(arena.title).is_not_empty()
		# Clear of the training ground and of each other.
		assert_float(arena.position.length()).is_greater(arena.radius + centre.radius + 10.0)
		for other: Arena in arenas:
			if other != arena:
				assert_float(arena.position.distance_to(other.position)).is_greater(
					arena.radius + other.radius
				)
	# Inside the invisible edge.
	var edge := world.get_node("Edge") as RingWall
	for arena: Arena in arenas:
		assert_float(arena.position.length() + arena.radius).is_less(edge.radius - 5.0)
	# Arena 1 holds the void camp and Arena 2 the wolves; the rest are empty.
	assert_object(world.get_node("%VoidPackSpawner").get_parent()).is_same(arenas[0])
	assert_object(world.get_node("%WolfSpawner").get_parent()).is_same(arenas[1])
	for arena in arenas.slice(2):
		assert_int(arena.get_child_count()).is_equal(0)
	assert_object(world.get_node("%FemaleDummySpawner").get_parent()).is_same(centre)


func test_training_ground_shows_all_base_gear_and_published_starter_weapons() -> void:
	var world: Node = auto_free((load(ZOO_MAP.scene_path) as PackedScene).instantiate())
	var shown := {}
	for pickup: ItemPickup in world.get_node("TrainingGround/Display").find_children(
		"*", "ItemPickup", true, false
	):
		var item := WeaponCatalog.find(pickup.weapon_id) if pickup.weapon_id != &"" else pickup.item
		assert_object(item).is_not_null()
		shown[item.resource_path] = true
	for folder: String in ["res://items/shields", "res://items/consumables",
			"res://items/equipment"]:
		for file in ResourceLoader.list_directory(folder):
			if not file.ends_with(".tres"):
				continue
			var path := folder.path_join(file)
			assert_bool(shown.has(path)).override_failure_message(
				"%s is not on the training ground" % path
			).is_true()

	for id: StringName in [&"generic_sword", &"generic_dagger", &"generic_spear", &"generic_halberd", &"iron_longsword"]:
		assert_bool(shown.has(WeaponCatalog.published_path(id))).is_true()


func test_chest_opens_through_loot_and_keeps_deposits() -> void:
	var game := scene_runner(GAME).scene() as Game
	var chest := game.world.get_node("TrainingGround/Display/StorageChest") as Node3D
	var target := chest.get_node("LootableComponent") as LootableComponent
	var controller := game.player.controller
	var screen := game.container_screen
	var stash := target.inventory
	var bread := preload("res://items/consumables/bread.tres")

	game.player.global_position = chest.global_position + Vector3.BACK * 1.3
	controller.aim_override = Vector3.FORWARD
	await get_tree().physics_frame
	controller.interact_override = true
	controller.interact_held_override = true
	await get_tree().physics_frame
	controller.interact_override = false
	controller.interact_held_override = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_object(screen.lootable).is_same(target)
	assert_bool(get_tree().paused).is_true()
	assert_bool(stash.is_empty()).is_true()
	assert_int(stash.get_slot_count()).is_equal(12)
	assert_int(screen.container_grid.columns).is_equal(4)
	var bag := game.player.inventory
	bag.add_item_at(10, bread)
	assert_bool(screen.send_to_other_side(screen.get_player_cell(10))).is_true()

	await get_tree().create_timer(0.34).timeout
	var lid := chest.get_node("Lid") as Node3D
	var interior := chest.get_node("Interior") as MeshInstance3D
	assert_float(lid.rotation.x).is_equal_approx(deg_to_rad(-105.0), 0.02)
	var interior_material := interior.material_override as StandardMaterial3D
	assert_bool(interior_material.albedo_color == Color.BLACK).is_true()

	screen.close()
	assert_bool(get_tree().paused).is_false()
	await get_tree().create_timer(0.34).timeout
	assert_float(lid.rotation.x).is_equal_approx(0.0, 0.02)
	assert_bool(screen.open_container(target)).is_true()
	assert_int(stash.count_of(bread)).is_equal(1)
	assert_int(screen.take_all()).is_equal(1)
	assert_bool(stash.is_empty()).is_true()


func test_weapon_rack_models_follow_items_while_looting() -> void:
	var game := scene_runner(GAME).scene() as Game
	var rack := game.world.get_node("TrainingGround/Display/WeaponRack")
	var target := rack.get_node("LootableComponent") as LootableComponent
	var mount := rack.get_node("Mounts/Slot3") as Marker3D
	var bag := game.player.inventory
	var screen := game.container_screen
	var spear := preload("res://data/weapons/generic_spear.tres")
	var shield := preload("res://items/shields/wooden_shield.tres")

	assert_object(target.inventory.get_slot(2).item).is_same(spear)
	assert_str((mount.get_child(0).get_child(0) as Node3D).scene_file_path).is_equal(
		spear.get_world_model().resource_path
	)
	assert_bool(screen.open_container(target)).is_true()
	assert_bool(screen.send_to_other_side(screen.get_container_cell(2))).is_true()
	await get_tree().process_frame
	assert_int(mount.get_child_count()).is_equal(0)

	bag.add_item_at(10, shield)
	assert_bool(screen.send_to_other_side(screen.get_player_cell(10))).is_false()
	assert_bool(screen.can_drop(
		screen.get_player_cell(10).get_payload(), screen.get_container_cell(2)
	)).is_false()
	for index in bag.get_slot_count():
		var stack := bag.get_slot(index)
		if stack != null and stack.item == spear:
			assert_bool(screen.send_to_other_side(screen.get_player_cell(index))).is_true()
			break
	await get_tree().process_frame
	assert_int(mount.get_child_count()).is_equal(1)
	assert_object(target.inventory.get_slot(2).item).is_same(spear)


func test_supply_box_preserves_its_remaining_stack_between_opens() -> void:
	var game := scene_runner(GAME).scene() as Game
	var box := game.world.get_node(
		"TrainingGround/Display/SupplyBox/LootableComponent"
	) as LootableComponent
	var screen := game.container_screen
	var potion := preload("res://items/consumables/health_potion.tres")

	assert_bool(screen.open_container(box)).is_true()
	assert_int(box.inventory.get_slot_count()).is_equal(4)
	assert_bool(screen.send_to_other_side(screen.get_container_cell(0))).is_true()
	screen.close()
	assert_bool(screen.open_container(box)).is_true()
	assert_object(screen.get_container_cell(1).item).is_same(potion)
	assert_int(screen.take_all()).is_equal(1)
