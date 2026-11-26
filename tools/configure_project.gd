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
	ProjectSettings.set_setting("application/run/main_scene", "res://ui/menus/main_menu/main_menu.tscn")
	ProjectSettings.set_setting("autoload/SceneRouter", "*res://autoload/scene_router.gd")
	var err := ProjectSettings.save()
	print("Saved project settings: ", error_string(err))
	quit()
