extends GdUnitTestSuite
## The pause menu: opening, pausing and its buttons.

const PAUSE_MENU := preload("res://ui/menus/pause_menu/pause_menu.tscn")

var _pause: PauseMenu


func before_test() -> void:
	_pause = PAUSE_MENU.instantiate()
	_pause.use_router = false
	add_child(_pause)


func after_test() -> void:
	_pause.free()
	get_tree().paused = false


func _pause_event() -> InputEventAction:
	var event := InputEventAction.new()
	event.action = &"pause"
	event.pressed = true
	return event


func test_starts_hidden_and_unpaused() -> void:
	assert_bool(_pause.is_open()).is_false()
	assert_bool(get_tree().paused).is_false()


func test_open_pauses_tree() -> void:
	_pause.open()
	assert_bool(_pause.is_open()).is_true()
	assert_bool(get_tree().paused).is_true()


func test_resume_closes_and_unpauses() -> void:
	_pause.open()
	_pause.resume_button.pressed.emit()
	assert_bool(_pause.is_open()).is_false()
	assert_bool(get_tree().paused).is_false()


func test_pause_action_toggles() -> void:
	_pause._unhandled_input(_pause_event())
	assert_bool(_pause.is_open()).is_true()
	_pause._unhandled_input(_pause_event())
	assert_bool(_pause.is_open()).is_false()


func test_cannot_open_when_disabled() -> void:
	_pause.can_pause = false
	_pause.open()
	assert_bool(_pause.is_open()).is_false()


func test_menu_buttons_emit() -> void:
	var events: Array[String] = []
	_pause.main_menu_pressed.connect(func() -> void: events.append("menu"))
	_pause.exit_game_pressed.connect(func() -> void: events.append("exit"))
	_pause.main_menu_button.pressed.emit()
	_pause.exit_button.pressed.emit()
	assert_array(events).contains_exactly(["menu", "exit"])


func test_pause_action_is_mapped() -> void:
	assert_bool(InputMap.has_action(&"pause")).is_true()
	assert_int(InputMap.action_get_events(&"pause").size()).is_equal(2)
