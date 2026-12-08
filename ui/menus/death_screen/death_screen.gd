class_name DeathScreen
extends CanvasLayer
## "You died" overlay: Retry (reload the current map) and Main Menu.
##
## Point [member health] at the player's HealthComponent and it shows itself
## on died. Given the player's [member ragdoll] too, it waits for the body to
## come to rest first, at most [member max_wait] seconds. Pauses the tree while
## shown and blocks [member pause_menu].

signal shown
signal retry_pressed
signal main_menu_pressed

@export var use_router: bool = true
## The player's health. Optional: show_screen() can be called directly.
@export var health: HealthComponent:
	set(value):
		if health != null and health.died.is_connected(_on_died):
			health.died.disconnect(_on_died)
		health = value
		if health != null and is_node_ready():
			health.died.connect(_on_died)
## Optional: the player's ragdoll, to wait for before showing.
@export var ragdoll: RagdollComponent
## Longest wait for the ragdoll, in seconds.
@export var max_wait: float = 2.0
## Pause menu to disable while this screen is up.
@export var pause_menu: PauseMenu

var _waiting: bool = false
var _wait_left: float = 0.0

@onready var retry_button: Button = %RetryButton
@onready var main_menu_button: Button = %MainMenuButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	retry_button.pressed.connect(retry_pressed.emit)
	main_menu_button.pressed.connect(main_menu_pressed.emit)
	if use_router:
		retry_pressed.connect(SceneRouter.reload_current_map)
		main_menu_pressed.connect(SceneRouter.leave_current_game)
		if SceneRouter.npc_test_draft != null:
			main_menu_button.text = "Return to NPC Creator"
		elif SceneRouter.weapon_test_id != &"":
			main_menu_button.text = "Return to Weapon Intake"
	if health != null and not health.died.is_connected(_on_died):
		health.died.connect(_on_died)


func _process(delta: float) -> void:
	# The wait stands still while the game is paused.
	if not _waiting or get_tree().paused:
		return
	if not health.is_dead():
		_waiting = false
		return
	_wait_left -= delta
	if _wait_left <= 0.0 or ragdoll == null or ragdoll.is_settled():
		show_screen()


func show_screen() -> void:
	_waiting = false
	if visible:
		return
	if pause_menu != null:
		pause_menu.close()
		pause_menu.can_pause = false
	show()
	get_tree().paused = true
	retry_button.grab_focus.call_deferred()
	shown.emit()


func _on_died() -> void:
	if ragdoll == null:
		show_screen()
		return
	_waiting = true
	_wait_left = max_wait
