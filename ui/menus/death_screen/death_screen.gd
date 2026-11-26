class_name DeathScreen
extends CanvasLayer
## "You died" overlay: Retry (reload the current map) and Main Menu.
##
## Point [member health] at the player's HealthComponent and it shows itself
## on died. Pauses the tree while shown and blocks [member pause_menu].

signal shown
signal retry_pressed
signal main_menu_pressed

@export var use_router: bool = true
## The player's health. Optional: show_screen() can be called directly.
@export var health: HealthComponent:
	set(value):
		if health != null and health.died.is_connected(show_screen):
			health.died.disconnect(show_screen)
		health = value
		if health != null and is_node_ready():
			health.died.connect(show_screen)
## Pause menu to disable while this screen is up.
@export var pause_menu: PauseMenu

@onready var retry_button: Button = %RetryButton
@onready var main_menu_button: Button = %MainMenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	retry_button.pressed.connect(retry_pressed.emit)
	main_menu_button.pressed.connect(main_menu_pressed.emit)
	if use_router:
		retry_pressed.connect(SceneRouter.reload_current_map)
		main_menu_pressed.connect(SceneRouter.goto_main_menu)
	if health != null and not health.died.is_connected(show_screen):
		health.died.connect(show_screen)


func show_screen() -> void:
	if visible:
		return
	if pause_menu != null:
		pause_menu.close()
		pause_menu.can_pause = false
	show()
	get_tree().paused = true
	retry_button.grab_focus.call_deferred()
	shown.emit()
