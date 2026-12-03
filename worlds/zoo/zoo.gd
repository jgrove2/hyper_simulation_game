class_name Zoo
extends Node3D
## The v0 game zoo. Spawns the player and the camera rig at %PlayerSpawn and
## wires the player's health to the death screen. Holds a sword pickup (the
## player starts with fists), a hostile humanoid NPC and a wolf with no AI yet.
## Whatever dies ragdolls and stays dead; the death screen waits for the
## player's body to come to rest. Item pickups (sword, potions, bread, armour) lie around the spawn
## and the inventory screen shows the player's bag. A dead NPC drops its
## weapon and can be looted (F) through the container screen. The HUD shows the
## player's health and stamina. Zones come later.

@export var player_scene: PackedScene
@export var camera_rig_scene: PackedScene

var player: VoidCreature
var camera_rig: CameraRig

@onready var player_spawn: Marker3D = %PlayerSpawn
@onready var death_screen: DeathScreen = $DeathScreen
@onready var inventory_screen: InventoryScreen = $InventoryScreen
## The looting menu (corpses), opened by the player's LootComponent.
@onready var container_screen: ContainerScreen = $ContainerScreen
@onready var player_hud: PlayerHud = $PlayerHud
## Hostile: attacks the player when they come near.
@onready var npc: Npc = %Npc
## No AI yet: it stands still, takes hits and dies (and stays dead).
@onready var wolf: Creature = %Wolf


func _ready() -> void:
	spawn_player()


func spawn_player() -> void:
	player = player_scene.instantiate()
	add_child(player)
	player.global_transform = player_spawn.global_transform
	camera_rig = camera_rig_scene.instantiate()
	camera_rig.target = player
	add_child(camera_rig)
	(player.controller as PlayerController).camera_rig = camera_rig
	death_screen.ragdoll = player.ragdoll
	death_screen.health = player.health
	inventory_screen.bind(player)
	container_screen.bind(player)
	player_hud.bind(player)
