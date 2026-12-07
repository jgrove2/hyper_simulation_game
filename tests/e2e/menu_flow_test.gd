extends GdUnitTestSuite
## Main menu -> appearance editor -> map select -> zoo, following the router's requests with real
## scenes (without swapping the test runner's own scene).


func before_test() -> void:
	SceneRouter.navigation_enabled = false


func after_test() -> void:
	SceneRouter.navigation_enabled = true
	SceneRouter.current_map = null
	SceneRouter.player_look = null
	get_tree().paused = false


func test_main_menu_to_zoo() -> void:
	var menu_runner := scene_runner(SceneRouter.MAIN_MENU_PATH)
	(menu_runner.scene() as MainMenu).start_button.pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.CUSTOMIZATION_PATH)

	var editor_runner := scene_runner(SceneRouter.last_requested_path)
	var editor := editor_runner.scene() as CharacterCustomization
	editor.body_option.select(1)
	editor.body_option.item_selected.emit(1)
	editor.hair_option.select(2)
	editor.hair_option.item_selected.emit(2)
	editor.facial_hair_option.select(1)
	editor.facial_hair_option.item_selected.emit(1)
	editor.eye_color.color = Color.SEA_GREEN
	editor.eye_color.color_changed.emit(Color.SEA_GREEN)
	assert_str(editor.preview.body.data.model_scene.resource_path).ends_with("void_female.glb")
	assert_str(editor.preview.body.get_appearance().top_shape.id).is_equal("side_swept")
	editor.confirm_button.pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.MAP_SELECT_PATH)

	var select_runner := scene_runner(SceneRouter.last_requested_path)
	var select := select_runner.scene() as MapSelect
	select.get_map_buttons()[0].pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.GAME_PATH)
	assert_str(SceneRouter.current_map.scene_path).is_equal("res://worlds/zoo/zoo.tscn")

	var game_runner := scene_runner(SceneRouter.last_requested_path)
	var game := game_runner.scene() as Game
	assert_str(game.world.scene_file_path).is_equal("res://worlds/zoo/zoo.tscn")
	assert_object(game.world.player_spawn).is_not_null()

	var look := game.player.get_appearance()
	assert_str(game.player.data.model_scene.resource_path).ends_with("void_female.glb")
	assert_str(look.top_shape.id).is_equal("side_swept")
	assert_str(look.face_shape.id).is_equal("brow_ridge")
	assert_that(look.eye_color).is_equal(Color.SEA_GREEN)
	assert_object(game.player_data.appearance).is_null()
	assert_str(game.player_data.body.model_scene.resource_path).ends_with("void_male.glb")


func test_returning_to_editor_restores_confirmed_look_and_back_discards_edits() -> void:
	var first_runner := scene_runner(SceneRouter.CUSTOMIZATION_PATH)
	var first := first_runner.scene() as CharacterCustomization
	first.eye_color.color_changed.emit(Color.GOLD)
	first.confirm_button.pressed.emit()

	var select_runner := scene_runner(SceneRouter.last_requested_path)
	(select_runner.scene() as MapSelect).back_button.pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.CUSTOMIZATION_PATH)
	var second_runner := scene_runner(SceneRouter.last_requested_path)
	var second := second_runner.scene() as CharacterCustomization
	assert_that(second.eye_color.color).is_equal(Color.GOLD)
	second.eye_color.color_changed.emit(Color.BLUE)
	second.back_button.pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.MAIN_MENU_PATH)
	assert_that(SceneRouter.player_look.appearance.eye_color).is_equal(Color.GOLD)
