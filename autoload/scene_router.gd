extends Node
## Global scene navigation (autoload "SceneRouter").
##
## Every scene change goes through here so menus stay dumb: they emit signals
## and the router decides what to load. A map runs inside the Game scene,
## which loads [member current_map]'s world. Remembers the current map so the
## death screen can reload it. Tests set [member navigation_enabled] to false
## and read [member last_requested_path] instead of changing scenes.

signal scene_change_requested(path: String)

const MAIN_MENU_PATH := "res://ui/menus/main_menu/main_menu.tscn"
const CUSTOMIZATION_PATH := "res://ui/character_customization/player_customization.tscn"
const MAP_SELECT_PATH := "res://ui/menus/map_select/map_select.tscn"
const SETTINGS_PATH := "res://ui/admin/settings.tscn"
const ADMIN_TOOLS_PATH := "res://ui/admin/admin_tools.tscn"
const NPC_CREATOR_PATH := "res://ui/admin/npc_creator.tscn"
const WEAPON_INTAKE_PATH := "res://ui/admin/weapon_admin_tool.tscn"
const ZOO := preload("res://worlds/maps/game_zoo.tres")
const GAME_PATH := "res://game/game.tscn"

## When false, requests are recorded but no scene is loaded and quit does
## nothing. For tests.
var navigation_enabled: bool = true
var player_look: CharacterLook
var current_map: MapData = null
## The draft and library path survive the round trip to the Zoo.
var npc_test_draft: CharacterData
var npc_test_library_path: String = ""
var npc_test_dirty: bool = false
var weapon_test_id: StringName
var last_requested_path: String = ""


func goto_main_menu() -> void:
	current_map = null
	_change_scene(MAIN_MENU_PATH)


func goto_settings() -> void:
	_change_scene(SETTINGS_PATH)


func goto_admin_tools() -> void:
	_change_scene(ADMIN_TOOLS_PATH)


func goto_npc_creator() -> void:
	current_map = null
	_change_scene(NPC_CREATOR_PATH)


func goto_weapon_intake() -> void:
	current_map = null
	_change_scene(WEAPON_INTAKE_PATH)


func test_npc(draft: CharacterData, library_path: String, dirty: bool) -> void:
	npc_test_draft = draft
	npc_test_library_path = library_path
	npc_test_dirty = dirty
	goto_map(ZOO)


func test_weapon(id: StringName) -> void:
	if WeaponCatalog.find(id) == null:
		return
	weapon_test_id = id
	goto_map(ZOO)


func leave_current_game() -> void:
	if npc_test_draft != null:
		goto_npc_creator()
	elif weapon_test_id != &"":
		goto_weapon_intake()
	else:
		goto_main_menu()


func goto_character_customization() -> void:
	_change_scene(CUSTOMIZATION_PATH)


func confirm_player_look(look: CharacterLook) -> void:
	player_look = look.copy()
	goto_map_select()


func goto_map_select() -> void:
	_change_scene(MAP_SELECT_PATH)


func goto_map(map: MapData) -> void:
	if map == null or map.scene_path.is_empty():
		push_error("SceneRouter.goto_map: map has no scene_path")
		return
	current_map = map
	_change_scene(GAME_PATH)


## Reloads the current map from scratch (zoo reset after death).
func reload_current_map() -> void:
	if current_map != null:
		goto_map(current_map)


func quit_game() -> void:
	if navigation_enabled:
		get_tree().quit()


func _change_scene(path: String) -> void:
	get_tree().paused = false
	last_requested_path = path
	scene_change_requested.emit(path)
	if navigation_enabled:
		get_tree().change_scene_to_file.call_deferred(path)
