class_name ClothingVisualComponent
extends Node
## Draws worn clothing on a void's PixelModel: every EquipmentData with a
## mesh (EquipmentData.get_mesh_scene) is put on the model's skeleton, so it
## plays every animation with the body.
##
## Clothing glbs (assets/characters/void_creature/clothing/<body>/) hold the
## garment skinned to the same Mixamo skeleton as the body, imported with the
## same bone map and rest fixer, so their skins line up with the body's
## Skeleton3D. Each garment mesh is moved under that skeleton in every model
## copy (drawn and shadow) and its skin is rebound by bone name, then dressed
## like a held weapon (toon shading, outline, shadow). The fit follows the
## body: void_female gets EquipmentData.female_mesh_scene.
##
## A garment with EquipmentData.cloth is a cape simulated at runtime: one
## ClothCloak is hung on the skeleton of the copy in the game world only (it
## draws and casts the shadow itself), so the cloth is stepped once. While a
## weapon or shield is equipped it is thrown back into a cape ([method
## is_armed]). In the
## pixel art modes it then only casts the shadow. Its hood (ClothHood, not
## simulated) goes on every copy like a skinned garment; putting the hood up
## or down swaps only the hood, so the cape keeps swinging.
##
## Skin under what is worn is hidden (EquipmentData.hides_body sets the void
## skin's clothing_mask), so the body never shows through as it moves.
##
## A hooded garment shows its hood down until [member hood_up] is set
## ([method toggle_hood]; the player's PlayerController binds "toggle_hood"),
## unless its hood is always up (ClothCloakData.hood_always_up, as on the
## linen cloak).
## While a hood is up, VoidAppearanceComponent hides hair that does not fit
## under it ([method covers_hair]).

## Sent when the hood goes up or down.
signal hood_changed(up: bool)

const CLOTH_SHADER := preload("res://components/visuals/cloth_toon.gdshader")

@export var model: PixelModel
## Optional. Left empty, a sibling named EquipmentComponent is used if the
## void has one. Without one, [method set_worn] dresses the void directly
## (the inventory preview copies the player's clothes this way).
@export var equipment: EquipmentComponent
## Hood up on hooded garments.
@export var hood_up: bool = false:
	set(value):
		if hood_up == value:
			return
		hood_up = value
		if is_node_ready():
			_rebuild_hoods()
		hood_changed.emit(hood_up)

## Worn garments by EquipmentComponent.Slot.
var _worn: Dictionary[int, EquipmentData] = {}
## Attached mesh nodes by slot (one per garment mesh per model copy).
var _nodes: Dictionary[int, Array] = {}


func _ready() -> void:
	if model != null:
		model.models_rebuilt.connect(_rebuild_all)
	if equipment == null and get_parent() != null:
		equipment = get_parent().get_node_or_null(^"EquipmentComponent") as EquipmentComponent
	if equipment != null:
		equipment.equipment_changed.connect(set_worn)
		equipment.equipment_changed.connect(_on_equipment_changed)
		for slot: int in EquipmentComponent.Slot.values():
			var item := equipment.get_equipped(slot)
			if item is EquipmentData:
				_worn[slot] = item
	_rebuild_all()


## Shows [param item] in [param slot] (null or a mesh-less item = nothing).
func set_worn(slot: int, item: ItemData) -> void:
	var covered := covers_hair()
	var garment := item as EquipmentData
	if garment != null and garment.has_visual():
		_worn[slot] = garment
	else:
		_worn.erase(slot)
	_rebuild_slot(slot)
	# A garment whose hood is always up covers the hair as it goes on.
	if covers_hair() != covered:
		hood_changed.emit(hood_up)


## The garment drawn in [param slot], or null.
func get_worn(slot: int) -> EquipmentData:
	return _worn.get(slot)


func toggle_hood() -> void:
	hood_up = not hood_up


## Whether a worn garment has a hood (so [method toggle_hood] does something).
func has_hood() -> bool:
	for item in _worn.values():
		if (item as EquipmentData).has_hood():
			return true
	return false


## True while a hood is up over the head: hair that does not fit under it
## should hide.
func covers_hair() -> bool:
	if hood_up and has_hood():
		return true
	for item in _worn.values():
		if (item as EquipmentData).wears_hood_up():
			return true
	return false


## Whether a weapon or shield is equipped: a cloth cloak is then thrown back
## into a cape behind the arms ([method ClothCloak.set_parted]).
func is_armed() -> bool:
	if equipment == null:
		return false
	return (
		equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND) != null
		or equipment.get_equipped(EquipmentComponent.Slot.OFF_HAND) != null
	)


## Garment mesh nodes attached for [param slot], in every model copy.
func get_slot_nodes(slot: int) -> Array:
	return _nodes.get(slot, []).filter(func(node: Node) -> bool: return is_instance_valid(node))


## Whether the model is the female body (picks the female fit).
func is_female_body() -> bool:
	return (
		model != null
		and model.model_scene != null
		and model.model_scene.resource_path.get_file().contains("female")
	)


## Bits of body skin hidden by what is worn (EquipmentData.hides_body).
func get_body_mask() -> int:
	var mask := 0
	for item in _worn.values():
		mask |= (item as EquipmentData).hides_body
	return mask


func _on_equipment_changed(slot: int, _item: ItemData) -> void:
	if slot != EquipmentComponent.Slot.MAIN_HAND and slot != EquipmentComponent.Slot.OFF_HAND:
		return
	for nodes: Array in _nodes.values():
		for node in nodes:
			if node is ClothCloak and is_instance_valid(node):
				(node as ClothCloak).set_parted(is_armed())


func _rebuild_all() -> void:
	for slot in _nodes.keys():
		_clear_slot(slot)
	for slot in _worn.keys():
		_attach(slot, _worn[slot])
	_apply_body_mask()


## Shows the hoods of what is worn up or down. A cloth cape keeps its cloth
## (only the hood is swapped), so it doesn't jump back to hanging at rest.
func _rebuild_hoods() -> void:
	for slot in _worn.keys():
		var item := _worn[slot]
		if not item.has_hood() or item.wears_hood_up():
			continue
		if item.cloth != null and item.hood_up_mesh_scene == null:
			var kept: Array = []
			for node in get_slot_nodes(slot):
				if node.has_meta(&"cloth_hood"):
					node.free()
				else:
					kept.append(node)
			kept.append_array(_attach_cloth_hood(item))
			_nodes[slot] = kept
		else:
			_clear_slot(slot)
			_attach(slot, item)
	_apply_body_mask()


func _rebuild_slot(slot: int) -> void:
	_clear_slot(slot)
	if _worn.has(slot):
		_attach(slot, _worn[slot])
	_apply_body_mask()


func _apply_body_mask() -> void:
	if model == null:
		return
	var mask := get_body_mask()
	for material in model.get_void_materials():
		material.set_shader_parameter(&"clothing_mask", mask)
	var cloak := false
	for item in _worn.values():
		cloak = cloak or (item as EquipmentData).hides_clothes_under
	for slot in _nodes.keys():
		var item := _worn.get(slot) as EquipmentData
		var hide := cloak and item != null and not item.hides_clothes_under
		for node in get_slot_nodes(slot):
			var mesh := node as MeshInstance3D
			for surface in mesh.get_surface_override_material_count():
				var material := mesh.get_surface_override_material(surface) as ShaderMaterial
				if material != null:
					material.set_shader_parameter(&"hide_under_cloak", hide)


func _clear_slot(slot: int) -> void:
	for node in _nodes.get(slot, []):
		if is_instance_valid(node):
			node.free()
	_nodes.erase(slot)


func _attach(slot: int, item: EquipmentData) -> void:
	if model == null or not model.is_node_ready():
		return
	var nodes: Array = []
	if item.cloth != null:
		nodes.append_array(_attach_cloth(item))
		if item.cloth.hood:
			nodes.append_array(_attach_cloth_hood(item))
	var scene := item.get_mesh_scene(is_female_body(), hood_up)
	if scene == null:
		_nodes[slot] = nodes
		return
	for copy in model.get_model_copies():
		var root: Node3D = copy[0]
		var skeletons := root.find_children("*", "Skeleton3D", true, false)
		if skeletons.is_empty():
			continue
		var skeleton := skeletons[0] as Skeleton3D
		var garment := scene.instantiate() as Node3D
		for node in garment.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			var source := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
			var local := mesh.transform if mesh.get_parent() == source else Transform3D.IDENTITY
			var skin := rebind_skin(mesh.skin, source, skeleton)
			mesh.get_parent().remove_child(mesh)
			mesh.owner = null
			mesh.name = "Clothing_%s_%s" % [item.id, mesh.name]
			skeleton.add_child(mesh)
			mesh.transform = local
			mesh.skin = skin
			mesh.skeleton = mesh.get_path_to(skeleton)
			model.dress(mesh, copy[1])
			nodes.append(mesh)
		garment.free()
	_nodes[slot] = nodes


## Hangs a ClothCloak cut from [param item]'s cloth on the game-world copy.
func _attach_cloth(item: EquipmentData) -> Array:
	for copy in model.get_model_copies():
		if copy[1]:
			continue
		var root: Node3D = copy[0]
		var skeletons := root.find_children("*", "Skeleton3D", true, false)
		if skeletons.is_empty():
			continue
		var skeleton := skeletons[0] as Skeleton3D
		var cloak := ClothCloak.create(item.cloth, skeleton)
		cloak.name = "Clothing_%s_cloth" % item.id
		skeleton.add_child(cloak)
		cloak.set_parted(is_armed(), true)
		model.dress(cloak, false)
		# The cloak rebuilds its mesh every step, which drops surface
		# overrides: the toon material goes on as the override for the node.
		var material := cloak.get_surface_override_material(0) as ShaderMaterial
		if material != null:
			material.shader = CLOTH_SHADER
			cloak.material_override = material
			cloak.set_surface_override_material(0, null)
		return [cloak]
	return []


## Puts the cloth cape's hood (ClothHood), up or down as [member hood_up]
## (always up if the cape says so), and its clasp on every model copy, like
## skinned garments.
func _attach_cloth_hood(item: EquipmentData) -> Array:
	var nodes: Array = []
	for copy in model.get_model_copies():
		var root: Node3D = copy[0]
		var skeletons := root.find_children("*", "Skeleton3D", true, false)
		if skeletons.is_empty() or not ClothHood.fits(skeletons[0]):
			continue
		var skeleton := skeletons[0] as Skeleton3D
		var hood := ClothHood.create(item.cloth, skeleton, hood_up or item.wears_hood_up())
		hood.name = "Clothing_%s_hood" % item.id
		hood.set_meta(&"cloth_hood", true)
		skeleton.add_child(hood)
		hood.skeleton = hood.get_path_to(skeleton)
		model.dress(hood, copy[1])
		var material := hood.get_surface_override_material(0) as ShaderMaterial
		if material != null:
			material.shader = CLOTH_SHADER
		nodes.append(hood)
		if item.cloth.clasp:
			var clasp := ClothHood.create_clasp(item.cloth, skeleton)
			clasp.name = "Clothing_%s_clasp" % item.id
			# Swapped with the hood (it never changes, but stays with it).
			clasp.set_meta(&"cloth_hood", true)
			skeleton.add_child(clasp)
			clasp.skeleton = clasp.get_path_to(skeleton)
			model.dress(clasp, copy[1])
			nodes.append(clasp)
	return nodes


## A copy of [param skin] whose binds name [param target]'s bones, taking
## each bind's bone name from the skin or from [param source].
static func rebind_skin(skin: Skin, source: Skeleton3D, target: Skeleton3D) -> Skin:
	if skin == null:
		return null
	var rebound := skin.duplicate() as Skin
	for bind in rebound.get_bind_count():
		var bone_name := rebound.get_bind_name(bind)
		if bone_name == &"" and source != null:
			var index := rebound.get_bind_bone(bind)
			if index >= 0 and index < source.get_bone_count():
				bone_name = source.get_bone_name(index)
		if bone_name == &"":
			continue
		rebound.set_bind_name(bind, bone_name)
		var target_index := target.find_bone(bone_name)
		if target_index != -1:
			rebound.set_bind_bone(bind, target_index)
		else:
			push_warning("ClothingVisualComponent: no bone %s on %s" % [bone_name, target.name])
	return rebound
