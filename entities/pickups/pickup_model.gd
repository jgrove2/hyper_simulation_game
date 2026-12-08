class_name PickupModel
extends RefCounted
## Builds the look of an ItemPickup: the item's world model
## ([method ItemData.get_world_model]), or a placeholder of boxes for items
## without one, and measures it so the pickup can fit its collision box.


## Whether [param item] has a model scene that can be shown.
static func has_model(item: ItemData) -> bool:
	var scene := item.get_world_model() if item != null else null
	return scene != null and scene.can_instantiate()


## A node named "Model" holding [param item]'s model or its placeholder.
static func build(item: ItemData) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	if has_model(item):
		var instance := item.get_world_model().instantiate()
		if item is WeaponData and instance is Node3D:
			instance.transform = item.get_model_scale_transform() * instance.transform
		root.add_child(instance)
	else:
		_add_placeholder(root, item)
	return root


## Box around every mesh under [param root], in root's own space.
static func mesh_bounds(root: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var box := local_transform(mesh, root) * mesh.mesh.get_aabb()
		bounds = box if first else bounds.merge(box)
		first = false
	return bounds


## [param node]'s transform relative to its ancestor [param root].
static func local_transform(node: Node3D, root: Node3D) -> Transform3D:
	var xform := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			xform = (current as Node3D).transform * xform
		current = current.get_parent()
	return xform


## A rough stand-in by item kind: a blade, a flask or a bundle.
static func _add_placeholder(root: Node3D, item: ItemData) -> void:
	var material := StandardMaterial3D.new()
	# Each part is [size, position].
	var parts: Array[Array]
	if item is WeaponData:
		material.albedo_color = Color(0.75, 0.77, 0.8)
		material.metallic = 0.6
		material.roughness = 0.35
		parts = [
			[Vector3(0.06, 0.7, 0.02), Vector3(0, 0.1, 0)],
			[Vector3(0.3, 0.05, 0.05), Vector3(0, -0.25, 0)],
			[Vector3(0.05, 0.18, 0.05), Vector3(0, -0.36, 0)],
		]
	elif item is ConsumableData:
		material.albedo_color = Color(0.8, 0.2, 0.25)
		parts = [
			[Vector3(0.18, 0.22, 0.18), Vector3(0, -0.2, 0)],
			[Vector3(0.07, 0.1, 0.07), Vector3(0, -0.04, 0)],
		]
	else:
		material.albedo_color = Color(0.55, 0.42, 0.3)
		parts = [[Vector3(0.3, 0.25, 0.2), Vector3(0, -0.2, 0)]]
	for part in parts:
		var box := BoxMesh.new()
		box.size = part[0]
		var mesh := MeshInstance3D.new()
		mesh.mesh = box
		mesh.set_surface_override_material(0, material)
		mesh.position = part[1]
		root.add_child(mesh)
