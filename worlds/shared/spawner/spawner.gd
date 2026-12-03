class_name Spawner
extends Marker3D
## Places a character made from [member character_data] at this marker.
##
## Levels hold spawners instead of characters, so a level is only terrain,
## props and spawners, and who appears is data. A spawned character becomes
## a child of the spawner. This one spawns once when the level loads;
## other spawners (waves, random tables, an NPC creator) can extend it and
## call [method spawn] when they choose.

signal spawned(creature: Creature)

## Who to spawn.
@export var character_data: CharacterData
## Which way the character faces when it appears.
@export var facing: FacingComponent.Direction = FacingComponent.Direction.SOUTH
## Spawn when the level loads. Off = only when [method spawn] is called.
@export var spawn_on_ready: bool = true

## Everything this spawner made, oldest first (dead ones included).
var spawned_creatures: Array[Creature] = []


func _ready() -> void:
	if spawn_on_ready:
		spawn()


## Builds one character from the data and places it here.
func spawn() -> Creature:
	if character_data == null:
		push_warning("Spawner %s has no character_data" % name)
		return null
	var creature := character_data.instantiate()
	var facing_component := creature.get_node_or_null(^"FacingComponent") as FacingComponent
	if facing_component != null:
		facing_component.facing = facing
	add_child(creature)
	spawned_creatures.append(creature)
	spawned.emit(creature)
	return creature


## The last character spawned, or null.
func get_creature() -> Creature:
	return spawned_creatures.back() if not spawned_creatures.is_empty() else null
