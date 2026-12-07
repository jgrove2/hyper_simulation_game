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
	assert_int(bodies.size()).is_equal(5)
	for body in bodies:
		assert_object(body.get_parent()).is_instanceof(Spawner)
	assert_object(world.get_node_or_null("%PlayerSpawn")).is_not_null()
	assert_object(world.get_node_or_null("%VoidBruteSpawner")).is_instanceof(Spawner)
	assert_object(world.get_node_or_null("%WolfSpawner")).is_instanceof(Spawner)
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
	# The spawners made the brute, the wolf pack, the first of the void
	# camp (the camp staggers its two) and the female dummy inside the world.
	var spawners := game.world.get_spawners()
	assert_int(spawners.size()).is_equal(4)
	for spawner in spawners:
		assert_object(spawner.get_creature()).is_not_null()
		# The placeholders are gone; only what it spawned is under it.
		var bodies := spawner.find_children("*", "CharacterBody3D", false, false)
		assert_int(bodies.size()).is_equal(spawner.spawned_creatures.size())
		assert_str(spawner.scene_file_path).is_equal("res://worlds/shared/spawner/spawner.tscn")
	var world := game.world
	assert_int((world.get_node("%VoidBruteSpawner") as Spawner).get_alive().size()).is_equal(1)
	assert_int((world.get_node("%WolfSpawner") as Spawner).get_alive().size()).is_equal(3)
	assert_int((world.get_node("%FemaleDummySpawner") as Spawner).get_alive().size()).is_equal(1)
	var camp := world.get_node("%VoidPackSpawner") as Spawner
	assert_int(camp.get_template_count()).is_equal(2)
	assert_int(camp.get_alive().size()).is_equal(1)
	assert_int(camp.get_pending_count()).is_equal(1)
	assert_int(get_tree().get_nodes_in_group(&"player").size()).is_equal(1)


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
	assert_vector(grass.size).is_equal(Vector2(40, 40))
	assert_float(grass.get_density_at(Vector3(10, 0, 10))).is_greater(0.0)
	assert_float(grass.get_density_at(Vector3(3, 0, -3))).is_equal(0.0)
	assert_float(grass.get_density_at(Vector3(0, 0, 0.5))).is_equal(0.0)
	assert_float(grass.get_density_at(Vector3(-8, 0, -3.5))).is_equal(0.0)
	assert_float(grass.get_density_at(Vector3(6, 0, -4))).is_equal(0.0)
