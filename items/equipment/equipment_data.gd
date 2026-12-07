class_name EquipmentData
extends ItemData
## Something worn: helmets, body armour, gloves, trousers, boots, and later
## shields in the off hand. Weapons are WeaponData and always go in the main
## hand; this class is for every other slot.
##
## [member mesh_scene] is for modular clothing: a mesh skinned to the shared
## Mixamo skeleton, drawn on the wearer by ClothingVisualComponent. Each body
## has its own fitted mesh ([member female_mesh_scene] for void_female). A
## hooded garment also has hood-up meshes; the wearer chooses which shows
## (ClothingVisualComponent.hood_up).
##
## A cape can instead be simulated as cloth at runtime: [member cloth] holds
## its cut (ClothCloakData) and ClothingVisualComponent hangs a ClothCloak on
## the wearer, with or without a mesh.

@export var slot: EquipmentComponent.Slot = EquipmentComponent.Slot.BODY
## Flat armor added to the wearer's hurtbox while worn.
@export var armor: float = 0.0
## Clothing mesh on the shared skeleton, fitted to void_male (and the default
## for any other body). Optional: armour without one shows nothing.
@export var mesh_scene: PackedScene
## The same garment fitted to void_female. Null = [member mesh_scene].
@export var female_mesh_scene: PackedScene
## Body skin this garment hides while worn (void_skin.gdshader drops it), so
## the body can't poke through. One bit per garment baked into the void
## bodies by tools/blender/bake_clothing_mask.py; keep the names in step.
@export_flags("Linen tunic", "Linen shirt", "Linen trousers", "Linen breeches", "Linen shorts", "Linen cape")
var hides_body: int = 0
## A cloak: the parts of other clothes baked as lying under it are hidden
## while it is worn (see toon_model.gdshader hide_under_cloak).
@export var hides_clothes_under: bool = false
## A cape simulated as cloth at runtime (ClothCloak), cut to each body.
@export var cloth: ClothCloakData
@export_group("Hood")
## Hood-up look of a hooded garment ([member mesh_scene] is the hood down).
## Null = no meshed hood (a cloth cape brings its own, ClothCloakData.hood).
@export var hood_up_mesh_scene: PackedScene
## Hood-up look on void_female. Null = [member hood_up_mesh_scene].
@export var female_hood_up_mesh_scene: PackedScene


## Whether the wearer draws anything for this garment.
func has_visual() -> bool:
	return mesh_scene != null or cloth != null


## Whether this garment has a hood that can be put up and down.
func has_hood() -> bool:
	return hood_up_mesh_scene != null or (cloth != null and cloth.hood and not cloth.hood_always_up)


## Whether this garment's hood is up whenever it is worn.
func wears_hood_up() -> bool:
	return cloth != null and cloth.hood and cloth.hood_always_up


## The mesh to draw on a body: [param female] picks the void_female fit,
## [param hood_up] the hood-up look when there is one. Null = nothing to draw.
func get_mesh_scene(female: bool = false, hood_up: bool = false) -> PackedScene:
	if hood_up and hood_up_mesh_scene != null:
		if female and female_hood_up_mesh_scene != null:
			return female_hood_up_mesh_scene
		return hood_up_mesh_scene
	if female and female_mesh_scene != null:
		return female_mesh_scene
	return mesh_scene


func _get_summary() -> String:
	return "%s, armor %.0f" % [EquipmentComponent.slot_name(slot), armor]
