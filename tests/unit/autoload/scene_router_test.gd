extends GdUnitTestSuite
## SceneRouter: going to the menus and maps, remembering and reloading the map.

const ZOO := preload("res://worlds/maps/game_zoo.tres")


func before_test() -> void:
	SceneRouter.navigation_enabled = false
	SceneRouter.current_map = null
	SceneRouter.last_requested_path = ""


func after_test() -> void:
	SceneRouter.navigation_enabled = true
	SceneRouter.current_map = null
	get_tree().paused = false


func test_goto_main_menu() -> void:
	SceneRouter.goto_main_menu()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.MAIN_MENU_PATH)


func test_goto_map_select() -> void:
	SceneRouter.goto_map_select()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.MAP_SELECT_PATH)


func test_goto_map_remembers_map() -> void:
	SceneRouter.goto_map(ZOO)
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.GAME_PATH)
	assert_object(SceneRouter.current_map).is_same(ZOO)


func test_reload_current_map() -> void:
	SceneRouter.goto_map(ZOO)
	SceneRouter.last_requested_path = ""
	SceneRouter.reload_current_map()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.GAME_PATH)


func test_reload_without_map_does_nothing() -> void:
	SceneRouter.reload_current_map()
	assert_str(SceneRouter.last_requested_path).is_empty()


func test_main_menu_forgets_map() -> void:
	SceneRouter.goto_map(ZOO)
	SceneRouter.goto_main_menu()
	assert_object(SceneRouter.current_map).is_null()


func test_scene_change_unpauses() -> void:
	get_tree().paused = true
	SceneRouter.goto_main_menu()
	assert_bool(get_tree().paused).is_false()


func test_scene_change_signal() -> void:
	var paths: Array[String] = []
	var record := func(p: String) -> void: paths.append(p)
	SceneRouter.scene_change_requested.connect(record)
	SceneRouter.goto_map_select()
	SceneRouter.scene_change_requested.disconnect(record)
	assert_array(paths).contains_exactly([SceneRouter.MAP_SELECT_PATH])
