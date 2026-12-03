class_name NpcProfile
extends Resource
## Who an NPC is: its name, body, look and gear. Pure data; Npc applies it.

@export var display_name: String = ""
## One of a kind (a named character), as opposed to a type with many copies.
@export var unique: bool = false
## Stats and model. Null keeps the scene's.
@export var body: VoidData
## Look. Null uses the body's.
@export var appearance: VoidAppearance
## Gear. Null = fists and an empty bag.
@export var loadout: Loadout

@export_group("Defence")
## Chance (0..1) to try to parry a light swing it sees coming.
@export_range(0.0, 1.0) var parry_chance: float = 0.0
## Seconds it needs to react to a swing (see NpcController.reaction_time).
@export var reaction_time: float = 0.18
## Most seconds its parry press lands early or late.
@export var parry_jitter: float = 0.08
## With a shield: chance (0..1) to raise it between its own swings.
@export_range(0.0, 1.0) var block_chance: float = 0.8


## Sets the body and look. Safe before or after the creature is ready.
func apply_body(creature: VoidCreature) -> void:
	if body != null:
		creature.data = body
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
