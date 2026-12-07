class_name VoidAppearanceComponent
extends Node
## Gives a void its own look on its PixelModel: skin shade, eye colour
## (pixel eyes and soft glow) and body shapes on the head bone.
##
## Body shapes are added to every copy of the model (drawn and shadow) under
## a BoneAttachment3D, then dressed like a held weapon, so they get the toon
## shading, the outline and the shadow. They use the void_skin material, so
## recolouring the skin recolours them too. Everything is applied again when
## the model is rebuilt. With an EquipmentComponent, anything worn in the
## HEAD slot hides the TOP shape, and so does a hood that is up
## (ClothingVisualComponent.covers_hair) unless the shape says it fits under
## a hood (a `fits_under_hood` property set true).

const SKIN_MATERIAL := &"void_skin"
const EYE_MATERIAL := &"void_eye"

## The shapes were sculpted around the original void_creature.glb skull.
## The newer skulls sit farther forward, and the female model is shorter.
const SHAPE_REST_OFFSETS := {
	"res://assets/characters/void_creature/void_male.glb": Vector3(0, 0, 0.050),
	"res://assets/characters/void_creature/void_female.glb": Vector3(0, -0.0833, 0.043),
}

@export var model: PixelModel
## Optional. Left empty, a sibling named EquipmentComponent is used if the
## void has one (the player does; NPCs may later).
@export var equipment: EquipmentComponent
## Optional. Left empty, a sibling named ClothingVisualComponent is used.
@export var clothing: ClothingVisualComponent

## The look to show. Null = the model's own look, no shapes.
var appearance: VoidAppearance:
	set(value):
		appearance = value
		apply()

## Attached shape nodes: [{region, node, shape}], one per shape per model copy.
var _shapes: Array[Dictionary] = []


func _ready() -> void:
	if model != null:
		model.models_rebuilt.connect(apply)
	if equipment == null and get_parent() != null:
		equipment = get_parent().get_node_or_null(^"EquipmentComponent") as EquipmentComponent
	if equipment != null:
		equipment.equipment_changed.connect(_on_equipment_changed)
	if clothing == null and get_parent() != null:
		clothing = get_parent().get_node_or_null(^"ClothingVisualComponent") as ClothingVisualComponent
	if clothing != null:
		clothing.hood_changed.connect(_on_hood_changed)
	apply()


## Shows [member appearance] on the model (again).
func apply() -> void:
	if model == null or not model.is_node_ready():
		return
	_clear_shapes()
	var look := appearance
	if look != null:
		for shape in [look.top_shape, look.face_shape]:
			if shape != null and shape.scene != null:
				_attach(shape)
	# After the shapes are dressed, so they take the skin shade too.
	var clear := Color(0, 0, 0, 0)
	model.set_surface_color(SKIN_MATERIAL, look.get_skin_color() if look != null else clear)
	if look != null:
		_tone_shapes(look.get_skin_color())
	model.set_surface_glow(EYE_MATERIAL, look.eye_color if look != null else clear)
	model.glow_color = look.eye_color if look != null else clear
	_update_visibility()


## Shape nodes on the drawn copy and the shadow copy, for [param region].
func get_shape_nodes(region: VoidBodyShape.Region) -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for entry in _shapes:
		if entry.region == region and is_instance_valid(entry.node):
			nodes.append(entry.node)
	return nodes


## True when the TOP shape is hidden (something is worn on the head).
func is_top_hidden() -> bool:
	return equipment != null and equipment.get_equipped(EquipmentComponent.Slot.HEAD) != null


func _attach(shape: VoidBodyShape) -> void:
	var model_path := model.model_scene.resource_path if model.model_scene != null else ""
	var offset: Vector3 = SHAPE_REST_OFFSETS.get(model_path, Vector3.ZERO)
	for copy in model.get_model_copies():
		var root: Node3D = copy[0]
		var skeletons := root.find_children("*", "Skeleton3D", true, false)
		if skeletons.is_empty():
			continue
		var skeleton := skeletons[0] as Skeleton3D
		var bone := skeleton.find_bone(shape.bone)
		if bone == -1:
			bone = skeleton.find_bone("mixamorig:" + shape.bone)
		if bone == -1:
			push_warning(
				"VoidAppearanceComponent: no bone %s for shape %s" % [shape.bone, shape.id]
			)
			continue
		var attachment := BoneAttachment3D.new()
		attachment.name = "BodyShape_%s" % shape.id
		attachment.bone_name = skeleton.get_bone_name(bone)
		skeleton.add_child(attachment)
		var mesh := shape.scene.instantiate() as Node3D
		attachment.add_child(mesh)
		# Convert the fitted model-space mesh to the attachment's rest space.
		var bone_rest := _transform_in(root, skeleton) * skeleton.get_bone_global_rest(bone)
		mesh.transform = bone_rest.affine_inverse() * Transform3D(Basis.IDENTITY, offset)
		model.dress(attachment, copy[1])
		_shapes.append({region = shape.region, node = attachment, shape = shape})


## Shapes with a tone get the skin shade shifted lighter or darker.
func _tone_shapes(skin: Color) -> void:
	for entry in _shapes:
		var tone: float = entry.shape.tone
		if tone == 0.0 or not is_instance_valid(entry.node):
			continue
		var color := skin.lightened(tone) if tone > 0.0 else skin.darkened(-tone)
		for node in entry.node.find_children("*", "MeshInstance3D", true, false):
			var mesh := node as MeshInstance3D
			for surface in mesh.get_surface_override_material_count():
				var material := mesh.get_surface_override_material(surface) as ShaderMaterial
				if material != null:
					material.set_shader_parameter(&"albedo", color)


func _clear_shapes() -> void:
	for entry in _shapes:
		if is_instance_valid(entry.node):
			entry.node.free()
	_shapes.clear()


## True when a hood is up and [param shape] does not fit under it.
func is_hidden_by_hood(shape: VoidBodyShape) -> bool:
	if clothing == null or not clothing.covers_hair():
		return false
	return not bool(shape.get(&"fits_under_hood")) if shape != null else true


func _update_visibility() -> void:
	var hide_top := is_top_hidden()
	for entry in _shapes:
		if is_instance_valid(entry.node) and entry.region == VoidBodyShape.Region.TOP:
			entry.node.visible = not hide_top and not is_hidden_by_hood(entry.shape)


func _on_equipment_changed(slot: EquipmentComponent.Slot, _item: ItemData) -> void:
	if slot == EquipmentComponent.Slot.HEAD or slot == EquipmentComponent.Slot.CLOAK:
		_update_visibility()


func _on_hood_changed(_up: bool) -> void:
	_update_visibility()


## [param node]'s transform relative to [param root] (an ancestor).
static func _transform_in(root: Node3D, node: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			result = (current as Node3D).transform * result
		current = current.get_parent()
	return result
