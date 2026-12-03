extends GdUnitTestSuite
## Loads the real zoo scene and checks its wiring.

const ZOO_MAP := preload("res://worlds/maps/game_zoo.tres")


func test_zoo_map_points_at_existing_scene() -> void:
	assert_bool(ResourceLoader.exists(ZOO_MAP.scene_path)).is_true()


func test_zoo_scene_wiring() -> void:
	var runner := scene_runner(ZOO_MAP.scene_path)
	var zoo := runner.scene()
	assert_object(zoo.get_node_or_null("%PlayerSpawn")).is_not_null()
	assert_object((zoo as Zoo).camera_rig.camera).is_instanceof(Camera3D)
	var pause := zoo.get_node("PauseMenu") as PauseMenu
	var death := zoo.get_node("DeathScreen") as DeathScreen
	assert_object(death.pause_menu).is_same(pause)
	assert_bool(pause.is_open()).is_false()


func test_pause_in_zoo() -> void:
	var runner := scene_runner(ZOO_MAP.scene_path)
	var pause := runner.scene().get_node("PauseMenu") as PauseMenu
	pause.open()
	assert_bool(get_tree().paused).is_true()
	pause.close()
	assert_bool(get_tree().paused).is_false()


func test_zoo_has_grass_everywhere_but_under_crates() -> void:
	var runner := scene_runner("res://worlds/zoo/zoo.tscn")
	var zoo := runner.scene() as Zoo
	var grass := zoo.get_node("Grass") as GrassField
	assert_vector(grass.size).is_equal(Vector2(40, 40))
	assert_float(grass.get_density_at(Vector3(10, 0, 10))).is_greater(0.0)
	assert_float(grass.get_density_at(Vector3(3, 0, -3))).is_equal(0.0)
