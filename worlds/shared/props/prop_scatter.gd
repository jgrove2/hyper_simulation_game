@tool
class_name PropScatter
extends Node3D
## Scatters many copies of small models (pebbles) over a rectangle of ground,
## one MultiMeshInstance3D per model, so hundreds cost a few draw calls. No
## collision. Placement is random but fixed by [member random_seed], and
## stays clear of [member clear_radius] around each Marker3D or Node3D given in
## [member keep_clear].

## Models to scatter (glb scenes); each copy picks one at random.
@export var models: Array[PackedScene] = []:
	set(value):
		models = value
		_rebuild_if_ready()
## Copies in total.
@export var count: int = 200:
	set(value):
		count = maxi(value, 0)
		_rebuild_if_ready()
## Ground area covered, in metres, centred on this node.
@export var size: Vector2 = Vector2(40.0, 40.0):
	set(value):
		size = value
		_rebuild_if_ready()
## Longest side of a copy in metres, picked between these two.
@export var item_size_range: Vector2 = Vector2(0.12, 0.3):
	set(value):
		item_size_range = value
		_rebuild_if_ready()
@export var random_seed: int = 1:
	set(value):
		random_seed = value
		_rebuild_if_ready()
## Spots to keep free, in this node's space (x, z, radius).
@export var keep_clear: Array[Vector3] = []:
	set(value):
		keep_clear = value
		_rebuild_if_ready()


func _ready() -> void:
	rebuild()


func _rebuild_if_ready() -> void:
	if is_node_ready():
		rebuild()


func rebuild() -> void:
	for child in get_children():
		if child is MultiMeshInstance3D:
			remove_child(child)
			child.queue_free()
	var sources := []
	for scene in models:
		if scene == null:
			continue
		var source := _first_mesh(scene)
		if not source.is_empty():
			sources.append(source)
	if sources.is_empty() or count == 0:
		return
	var placements := compute_placements(sources.map(func(source): return source.mesh))
	for i in sources.size():
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = sources[i].mesh
		multimesh.instance_count = placements[i].size()
		for j in placements[i].size():
			multimesh.set_instance_transform(j, placements[i][j])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.material_override = sources[i].material
		add_child(instance)


## Where each copy goes: for each mesh, the transforms of its copies.
func compute_placements(meshes: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var placements: Array = meshes.map(func(_m): return [])
	var tries := 0
	var placed := 0
	while placed < count and tries < count * 10:
		tries += 1
		var at := Vector2(
			rng.randf_range(-size.x, size.x) * 0.5, rng.randf_range(-size.y, size.y) * 0.5
		)
		if _blocked(at):
			continue
		var pick := rng.randi() % meshes.size()
		var bounds: AABB = meshes[pick].get_aabb()
		var scale := rng.randf_range(item_size_range.x, item_size_range.y) / maxf(
			bounds.get_longest_axis_size(), 0.0001
		)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale)
		var lift := -bounds.position.y * scale
		placements[pick].append(Transform3D(basis, Vector3(at.x, lift, at.y)))
		placed += 1
	return placements


func _blocked(at: Vector2) -> bool:
	for spot in keep_clear:
		if at.distance_to(Vector2(spot.x, spot.y)) < spot.z:
			return true
	return false


## The first mesh in a model with its material (and the model's own scale).
func _first_mesh(scene: PackedScene) -> Dictionary:
	var model := scene.instantiate()
	var found := {}
	for node in [model] + model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance != null and mesh_instance.mesh != null:
			found = {
				"mesh": mesh_instance.mesh,
				"material": mesh_instance.get_active_material(0),
			}
			break
	model.free()
	return found
