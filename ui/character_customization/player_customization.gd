extends CharacterCustomization
## Wires the shared editor into the Start Game flow.

const PLAYER_PROFILE := preload("res://entities/characters/player/player.tres")


func _ready() -> void:
	base_body = PLAYER_PROFILE.body as VoidData
	initial_look = SceneRouter.player_look
	confirmed.connect(SceneRouter.confirm_player_look)
	canceled.connect(SceneRouter.goto_main_menu)
	super()
