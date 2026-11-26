class_name Zoo
extends Node3D
## The v0 game zoo. Spawns the player and the camera rig at %PlayerSpawn and
## wires the player's health to the death screen. Zones come later.

@export var player_scene: PackedScene
@export var camera_rig_scene: PackedScene

var player: Human
var camera_rig: CameraRig

@onready var player_spawn: Marker3D = %PlayerSpawn
@onready var death_screen: DeathScreen = $DeathScreen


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
	death_screen.health = player.health
