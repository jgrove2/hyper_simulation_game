class_name CharacterData
extends Resource
## Everything that makes a character someone: the body it uses (mesh and
## stats), its look, its starting gear and its brain. Pure data: Spawners and
## the Game build characters from it with [method instantiate], and Character
## applies it.

## Which brain drives the character.
enum Brain {
	## Stands still (animals until their AI exists).
	NONE,
	## Reads the player's devices (PlayerController).
	PLAYER,
	## Hostile humanoid AI (NpcController).
	AI,
}

const DEFAULT_SCENE_PATH := "res://entities/characters/character.tscn"

@export var display_name: String = ""
## One of a kind (a named character), as opposed to a type with many copies.
@export var unique: bool = false
## The scene to build. Null = the shared Character scene. Bodies that are not
## humanoid (the wolf) bring their own scene.
@export var scene: PackedScene
## Stats and model. Null keeps the scene's.
@export var body: CreatureData
## Look (humanoids). Null keeps the character's own look, else the body's.
@export var appearance: VoidAppearance
## Authored look. When set, uses the body as the base for NPC tuning.
@export var look: CharacterLook
## Gear (humanoids). Null = fists and an empty bag.
@export var loadout: Loadout
@export var brain: Brain = Brain.AI
## Drops held gear and makes the corpse inventory accessible on death.
@export var drops_loot: bool = true

@export_group("Defence")
## Chance (0..1) to try to parry a light swing it sees coming.
@export_range(0.0, 1.0) var parry_chance: float = 0.0
## Seconds it needs to react to a swing (see NpcController.reaction_time).
@export var reaction_time: float = 0.18
## Most seconds its parry press lands early or late.
@export var parry_jitter: float = 0.08
## With a shield: chance (0..1) to raise it between its own swings.
@export_range(0.0, 1.0) var block_chance: float = 0.8


## Builds the character, not yet in the tree. Add it to the tree to make it
## ready; that applies the data.
func instantiate() -> Creature:
	var packed: PackedScene = scene if scene != null else load(DEFAULT_SCENE_PATH)
	var creature := packed.instantiate() as Creature
	if creature is Character:
		(creature as Character).character_data = self
	elif body != null:
		creature.data = body
	return creature


## Sets the body and look. Safe before or after the creature is ready.
func apply_body(creature: VoidCreature) -> void:
	if look != null and look.race != null:
		creature.data = look.make_body(body as VoidData)
		creature.appearance = look.appearance
	else:
		if body != null:
			creature.data = body
		if appearance != null:
			creature.appearance = appearance
	if creature.is_node_ready():
		creature.apply_data()


## Puts the gear on. The creature's components must be ready.
func apply_loadout(inventory: InventoryComponent, equipment: EquipmentComponent) -> void:
	if loadout != null:
		loadout.apply(inventory, equipment)


## Hands the fighting habits to the brain.
func apply_combat(controller: NpcController) -> void:
	if controller == null:
		return
	controller.parry_chance = parry_chance
	controller.reaction_time = reaction_time
	controller.parry_jitter = parry_jitter
	controller.block_chance = block_chance
