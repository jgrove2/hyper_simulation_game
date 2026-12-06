class_name ItemOutline
extends Node3D
## The glow line around a focused ItemPickup: an inverted hull, a slightly
## grown copy of each of the item's meshes ([method Mesh.create_outline])
## drawn in one flat colour behind the item, so only a rim shows around it.
## The item's own meshes and their (shared) materials are left untouched.

@export var color: Color = Color(1.0, 0.86, 0.35)
## How far the line reaches past the item, metres.
@export var width: float = 0.025


## Rings every mesh under [param model] (the pickup's look). The outline
## becomes a child of [param model], so it moves and tumbles with it.
func build(model: Node3D) -> void:
	name = "Outline"
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.disable_receive_shadows = true
	material.disable_fog = true
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var source := node as MeshInstance3D
		if source.mesh == null or source.mesh.get_surface_count() == 0:
			continue
		var hull := MeshInstance3D.new()
		hull.name = "Hull"
		hull.mesh = source.mesh.create_outline(width / _scale_of(source, model))
		hull.material_override = material
		hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hull.transform = PickupModel.local_transform(source, model)
		add_child(hull)
	model.add_child(self)


## The hull meshes (one per mesh of the item).
func get_hulls() -> Array[MeshInstance3D]:
	var hulls: Array[MeshInstance3D] = []
	for child in get_children():
		if child is MeshInstance3D:
			hulls.append(child as MeshInstance3D)
	return hulls


## Average scale from [param node]'s space to [param model]'s, so the line is
## as wide on a scaled-down imported mesh as on any other.
static func _scale_of(node: Node3D, model: Node3D) -> float:
	var basis := PickupModel.local_transform(node, model).basis
	return maxf((basis.x.length() + basis.y.length() + basis.z.length()) / 3.0, 0.0001)
