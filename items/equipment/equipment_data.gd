class_name EquipmentData
extends ItemData
## Something worn: helmets, body armour, gloves, trousers, boots, and later
## shields in the off hand. Weapons are WeaponData and always go in the main
## hand; this class is for every other slot.
##
## [member mesh_scene] is for modular clothing: a mesh skinned to the shared
## Mixamo skeleton. Nothing draws it yet; a clothing visual will listen to
## EquipmentComponent.equipment_changed and attach it.

@export var slot: EquipmentComponent.Slot = EquipmentComponent.Slot.BODY
## Flat armor added to the wearer's hurtbox while worn.
@export var armor: float = 0.0
## Clothing mesh on the shared skeleton. Optional; unused until clothing
## visuals exist.
@export var mesh_scene: PackedScene


func _get_summary() -> String:
	return "%s, armor %.0f" % [EquipmentComponent.slot_name(slot), armor]
