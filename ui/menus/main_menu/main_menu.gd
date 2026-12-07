class_name MainMenu
extends Control
## Start screen: Start Game, Settings and Exit Game. Emits signals; when
## [member use_router] is on, SceneRouter acts on them.

signal start_game_pressed
signal settings_pressed
signal exit_game_pressed

## Connect the signals to SceneRouter. Tests turn this off.
@export var use_router: bool = true

@onready var start_button: Button = %StartButton
@onready var exit_button: Button = %ExitButton


func _ready() -> void:
	start_button.pressed.connect(start_game_pressed.emit)
	%SettingsButton.pressed.connect(settings_pressed.emit)
	exit_button.pressed.connect(exit_game_pressed.emit)
	if use_router:
		start_game_pressed.connect(SceneRouter.goto_character_customization)
		settings_pressed.connect(SceneRouter.goto_settings)
		exit_game_pressed.connect(SceneRouter.quit_game)
	start_button.grab_focus.call_deferred()
