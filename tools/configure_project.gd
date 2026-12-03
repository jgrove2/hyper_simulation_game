extends SceneTree
## Writes input actions and the main scene into project.godot.
## Run: godot --headless --path . --script res://tools/configure_project.gd


func _init() -> void:
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	esc.device = -1
	start.device = -1
	ProjectSettings.set_setting("input/pause", {"deadzone": 0.2, "events": [esc, start]})
	_action("move_forward", [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_action("move_back", [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_action("move_left", [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_action("move_right", [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_action("aim_up", [_axis(JOY_AXIS_RIGHT_Y, -1.0)])
	_action("aim_down", [_axis(JOY_AXIS_RIGHT_Y, 1.0)])
	_action("aim_left", [_axis(JOY_AXIS_RIGHT_X, -1.0)])
	_action("aim_right", [_axis(JOY_AXIS_RIGHT_X, 1.0)])
	_action("attack", [_mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_action("block", [_mouse(MOUSE_BUTTON_RIGHT), _button(JOY_BUTTON_LEFT_SHOULDER)])
	_action("camera_rotate_left", [_key(KEY_Q), _button(JOY_BUTTON_DPAD_LEFT)])
	_action("camera_rotate_right", [_key(KEY_E), _button(JOY_BUTTON_DPAD_RIGHT)])
	_action("zoom_in", [_wheel(MOUSE_BUTTON_WHEEL_UP), _button(JOY_BUTTON_DPAD_UP)])
	_action("zoom_out", [_wheel(MOUSE_BUTTON_WHEEL_DOWN), _button(JOY_BUTTON_DPAD_DOWN)])
	_action("interact", [_key(KEY_F), _button(JOY_BUTTON_X)])
	_action("show_pickups", [_key(KEY_CTRL)])
	_action("cycle_pickup", [_key(KEY_TAB)])
	_action("inventory", [_key(KEY_I), _button(JOY_BUTTON_BACK)])
	ProjectSettings.set_setting(
		"application/run/main_scene", "res://ui/menus/main_menu/main_menu.tscn"
	)
	ProjectSettings.set_setting("layer_names/3d_physics/layer_1", "world")
	ProjectSettings.set_setting("layer_names/3d_physics/layer_3", "hurtboxes")
	ProjectSettings.set_setting("autoload/SceneRouter", "*res://autoload/scene_router.gd")
	ProjectSettings.set_setting("rendering/textures/canvas_textures/default_texture_filter", 0)
	var err := ProjectSettings.save()
	print("Saved project settings: ", error_string(err))
	quit()


func _action(name: String, events: Array) -> void:
	ProjectSettings.set_setting("input/" + name, {"deadzone": 0.2, "events": events})


func _key(keycode: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = keycode
	e.device = -1
	return e


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	e.device = -1
	return e


func _button(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.device = -1
	return e


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.device = -1
	return e


func _wheel(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.device = -1
	return e
