class_name Npc
extends VoidCreature
## A humanoid NPC: a VoidCreature with a brain (NpcController), a bag and
## worn gear, made into someone by its [member profile].

@export var profile: NpcProfile

@onready var inventory: InventoryComponent = $InventoryComponent
@onready var equipment: EquipmentComponent = $EquipmentComponent


func _ready() -> void:
	if profile != null:
		profile.apply_body(self)
	super()
	if profile != null:
		profile.apply_loadout(inventory, equipment)
		profile.apply_combat(controller as NpcController)


func get_display_name() -> String:
	if profile != null and not profile.display_name.is_empty():
		return profile.display_name
	return data.display_name if data != null else ""
