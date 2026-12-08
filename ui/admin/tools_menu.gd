extends Control

@export var admin_tools: bool = false


func _ready() -> void:
	if admin_tools:
		%Title.text = "Admin Tools"
		%OpenButton.text = "NPC Creator"
		%OpenButton.pressed.connect(SceneRouter.goto_npc_creator)
		%WeaponIntakeButton.show()
		%WeaponIntakeButton.pressed.connect(SceneRouter.goto_weapon_intake)
		%BackButton.pressed.connect(SceneRouter.goto_settings)
	else:
		%OpenButton.pressed.connect(SceneRouter.goto_admin_tools)
		%BackButton.pressed.connect(SceneRouter.goto_main_menu)
	%OpenButton.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		%BackButton.pressed.emit()
