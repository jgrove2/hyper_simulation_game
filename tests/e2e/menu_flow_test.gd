extends GdUnitTestSuite
## Main menu -> map select -> zoo, following the router's requests with real
## scenes (without swapping the test runner's own scene).


func before_test() -> void:
	SceneRouter.navigation_enabled = false


func after_test() -> void:
	SceneRouter.navigation_enabled = true
	SceneRouter.current_map = null
	get_tree().paused = false


func test_main_menu_to_zoo() -> void:
	var menu_runner := scene_runner(SceneRouter.MAIN_MENU_PATH)
	(menu_runner.scene() as MainMenu).start_button.pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.MAP_SELECT_PATH)

	var select_runner := scene_runner(SceneRouter.last_requested_path)
	var select := select_runner.scene() as MapSelect
	select.get_map_buttons()[0].pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal("res://worlds/zoo/zoo.tscn")

	var zoo_runner := scene_runner(SceneRouter.last_requested_path)
	assert_object(zoo_runner.scene().get_node_or_null("%PlayerSpawn")).is_not_null()
