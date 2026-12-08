class_name Character
extends VoidCreature
## The one humanoid scene the player and every NPC use: a VoidCreature with a
## bag, worn gear and a brain, made into someone by its
## [member character_data].
##
## The scene holds the nodes of every brain. When it becomes ready it keeps
## the ones its data's brain needs and frees the rest: the player keeps the
## PlayerController with its pickup and loot components and their prompts;
## an AI keeps the NpcController and the NavigationAgent3D. Without data it
## is a plain hostile NPC.

## Who this is. Set before the character enters the tree.
@export var character_data: CharacterData

@export_group("Brain nodes")
## Kept only for the PLAYER brain.
@export var player_nodes: Array[Node] = []
## Kept only for the AI brain.
@export var ai_nodes: Array[Node] = []
## Kept only when the data says the corpse drops loot.
@export var loot_nodes: Array[Node] = []

@onready var inventory: InventoryComponent = $InventoryComponent
@onready var equipment: EquipmentComponent = $EquipmentComponent


func _ready() -> void:
	if character_data != null:
		character_data.apply_body(self)
	_set_up_brain()
	super()
	if weapon.weapon != null:
		weapon.equip(WeaponCatalog.find(weapon.weapon.id))
	if character_data != null:
		character_data.apply_loadout(inventory, equipment)
		character_data.apply_combat(controller as NpcController)


func get_brain() -> CharacterData.Brain:
	return character_data.brain if character_data != null else CharacterData.Brain.AI


func get_display_name() -> String:
	if character_data != null and not character_data.display_name.is_empty():
		return character_data.display_name
	return data.display_name if data != null else ""


## Keeps the brain the data asks for and frees the nodes of the others.
func _set_up_brain() -> void:
	var brain := get_brain()
	var drops_loot := character_data.drops_loot if character_data != null else true
	player_nodes = _keep(player_nodes, brain == CharacterData.Brain.PLAYER)
	ai_nodes = _keep(ai_nodes, brain == CharacterData.Brain.AI)
	loot_nodes = _keep(loot_nodes, drops_loot)
	match brain:
		CharacterData.Brain.PLAYER:
			controller = $PlayerController
			add_to_group(&"player")
		CharacterData.Brain.AI:
			controller = $NpcController
			add_to_group(&"npc")
		_:
			controller = null


## Returns [param nodes] when kept; otherwise frees them and returns none.
func _keep(nodes: Array[Node], keep: bool) -> Array[Node]:
	if keep:
		return nodes
	for node in nodes:
		if node != null:
			node.get_parent().remove_child(node)
			node.free()
	return []
