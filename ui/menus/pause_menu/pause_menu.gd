class_name PauseMenu
extends CanvasLayer
## In-game pause overlay: Resume, Main Menu, Exit Game.
##
## Toggled by the "pause" action (Esc / gamepad Start). Pauses the scene
## tree while open; it keeps running itself (process_mode ALWAYS).
## Set [member can_pause] false while another overlay owns the screen
## (death screen, inventory). While it is false the pause action is left
## for that overlay (Esc closes the inventory).

signal opened
signal closed
signal main_menu_pressed
signal exit_game_pressed

@export var use_router: bool = true
var can_pause: bool = true

@onready var resume_button: Button = %ResumeButton
@onready var main_menu_button: Button = %MainMenuButton
@onready var exit_button: Button = %ExitButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	resume_button.pressed.connect(close)
	main_menu_button.pressed.connect(main_menu_pressed.emit)
	exit_button.pressed.connect(exit_game_pressed.emit)
	if use_router:
		main_menu_pressed.connect(SceneRouter.leave_current_game)
		if SceneRouter.npc_test_draft != null:
			main_menu_button.text = "Return to NPC Creator"
		elif SceneRouter.weapon_test_id != &"":
			main_menu_button.text = "Return to Weapon Intake"
		exit_game_pressed.connect(SceneRouter.quit_game)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause") and (can_pause or is_open()):
		get_viewport().set_input_as_handled()
		toggle()


func is_open() -> bool:
	return visible


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func open() -> void:
	if is_open() or not can_pause:
		return
	show()
	get_tree().paused = true
	resume_button.grab_focus.call_deferred()
	opened.emit()


func close() -> void:
	if not is_open():
		return
	hide()
	get_tree().paused = false
	closed.emit()
