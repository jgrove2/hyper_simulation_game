class_name Game
extends Node3D
## The main game scene. It owns the player, the camera rig and the HUD and
## menus, and loads one World at a time under itself. Worlds can be swapped
## with [method load_world]; the player stays and moves to the new world's
## PlayerSpawn.
##
## It loads the map SceneRouter was asked for, or [member default_world] when
## the scene runs on its own (from the editor or a test).

const WEAPON_SPAWN := preload("res://worlds/shared/spawner/weapon_spawn_point.tscn")

signal world_loaded(world: World)

## Who the player is.
@export var player_data: CharacterData
## Loaded when SceneRouter has no current map.
@export var default_world: PackedScene
@export var camera_rig_scene: PackedScene

var player: Character
var world: World
var camera_rig: CameraRig

@onready var player_hud: PlayerHud = $PlayerHud
@onready var help_label: Label = $Hud/HelpLabel
@onready var pause_menu: PauseMenu = $PauseMenu
@onready var death_screen: DeathScreen = $DeathScreen
@onready var inventory_screen: InventoryScreen = $InventoryScreen
## The looting menu (corpses), opened by the player's LootComponent.
@onready var container_screen: ContainerScreen = $ContainerScreen
@onready var _controls_text: String = help_label.text


func _ready() -> void:
	var map := SceneRouter.current_map
	var scene: PackedScene = default_world
	if map != null and not map.scene_path.is_empty():
		scene = load(map.scene_path)
	load_world(scene)


## Replaces the current world with a new one made from [param scene] and puts
## the player at its PlayerSpawn. The first call also spawns the player.
func load_world(scene: PackedScene) -> void:
	if world != null:
		container_screen.close()
		remove_child(world)
		world.queue_free()
	world = scene.instantiate() as World
	world.name = "World"
	add_child(world)
	move_child(world, 0)
	if player == null:
		_spawn_player()
	player.global_transform = world.player_spawn.global_transform
	if camera_rig == null:
		_spawn_camera_rig()
	_face_spawn()
	if SceneRouter.npc_test_draft != null:
		_spawn_test_npc()
	if SceneRouter.weapon_test_id != &"":
		_spawn_test_weapon(SceneRouter.weapon_test_id)
	inventory_screen.drop_parent = world
	help_label.text = _controls_text
	if not world.hint.is_empty():
		help_label.text += " " + world.hint
	if SceneRouter.npc_test_draft != null:
		help_label.text = "NPC playtest · %s · Pause to return to NPC Creator" % SceneRouter.npc_test_draft.display_name
	elif SceneRouter.weapon_test_id != &"":
		help_label.text = "Weapon playtest · Pause to return to Weapon Intake"
	world_loaded.emit(world)


func _spawn_test_npc() -> void:
	var npc := SceneRouter.npc_test_draft.instantiate() as Character
	var forward := camera_rig.get_forward()
	forward.y = 0.0
	var spawn_position := player.global_position + forward.normalized() * 3.0
	npc.position = world.to_local(spawn_position)
	npc.name = "NpcPlaytest"
	world.add_child(npc)
	npc.facing.face_towards(-forward)


func _spawn_test_weapon(id: StringName) -> void:
	if WeaponCatalog.find(id) == null:
		return
	var pickup := WEAPON_SPAWN.instantiate() as ItemPickup
	pickup.name = "WeaponPlaytest"
	pickup.weapon_id = id
	var forward := camera_rig.get_forward()
	forward.y = 0.0
	pickup.position = world.to_local(player.global_position + forward.normalized() * 2.0 + Vector3.UP * 0.45)
	world.add_child(pickup)


## Puts the camera behind the player, both looking the way the spawn does.
func _face_spawn() -> void:
	camera_rig.yaw = world.player_spawn.global_rotation.y
	camera_rig.snap_to_target()
	player.facing.face_towards(camera_rig.get_forward())


func _spawn_player() -> void:
	var profile := player_data
	if SceneRouter.player_look != null and SceneRouter.current_map != null:
		profile = SceneRouter.player_look.apply_to(player_data)
	player = profile.instantiate() as Character
	player.name = "Player"
	add_child(player)
	death_screen.ragdoll = player.ragdoll
	death_screen.health = player.health
	inventory_screen.bind(player)
	container_screen.bind(player)
	player_hud.bind(player)


func _spawn_camera_rig() -> void:
	camera_rig = camera_rig_scene.instantiate()
	camera_rig.target = player
	add_child(camera_rig)
	(player.controller as PlayerController).camera_rig = camera_rig
