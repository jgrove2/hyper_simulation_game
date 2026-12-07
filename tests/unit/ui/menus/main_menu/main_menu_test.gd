extends GdUnitTestSuite
## The main menu: its buttons and routing to customization.

const MAIN_MENU := preload("res://ui/menus/main_menu/main_menu.tscn")

var _menu: MainMenu


func before_test() -> void:
	_menu = MAIN_MENU.instantiate()
	_menu.use_router = false
	add_child(_menu)


func after_test() -> void:
	_menu.free()


func test_has_start_and_exit_buttons() -> void:
	assert_str(_menu.start_button.text).is_equal("Start Game")
	assert_str(_menu.exit_button.text).is_equal("Exit Game")


func test_start_button_emits_signal() -> void:
	var count := [0]
	_menu.start_game_pressed.connect(func() -> void: count[0] += 1)
	_menu.start_button.pressed.emit()
	assert_int(count[0]).is_equal(1)


func test_exit_button_emits_signal() -> void:
	var count := [0]
	_menu.exit_game_pressed.connect(func() -> void: count[0] += 1)
	_menu.exit_button.pressed.emit()
	assert_int(count[0]).is_equal(1)


func test_routes_to_customization() -> void:
	SceneRouter.navigation_enabled = false
	var routed := MAIN_MENU.instantiate() as MainMenu
	add_child(routed)
	routed.start_button.pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.CUSTOMIZATION_PATH)
	routed.free()
	SceneRouter.navigation_enabled = true
