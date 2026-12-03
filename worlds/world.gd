class_name World
extends Node3D
## A level the Game can load: terrain, props, pickups and Spawners. It holds no
## player, camera or HUD; the Game brings those and puts the player at
## [member player_spawn].

## A line about this world for the help text, under the controls.
@export_multiline var hint: String = ""

@onready var player_spawn: Marker3D = %PlayerSpawn


## Every Spawner in this world.
func get_spawners() -> Array[Spawner]:
	var spawners: Array[Spawner] = []
	for node in find_children("*", "Marker3D", true, false):
		if node is Spawner:
			spawners.append(node)
	return spawners
