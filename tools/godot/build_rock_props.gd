extends SceneTree
## Builds one prop scene per rock model in assets/props/geology/rocks/:
## a StaticBody3D in the "grass_blocker" group holding the model, scaled to a
## game size, with its base on y = 0 and centred on the origin, plus a convex
## collision shape. The Everything Library sizes don't match each other, so
## every variant of a kind is scaled by one factor (SIZES / that kind's median
## longest side), which keeps the variants' differences. Re-run after adding
## models or changing SIZES:
##   godot --headless --path . -s tools/godot/build_rock_props.gd

const MODELS := "res://assets/props/geology/rocks/"
const OUT := "res://worlds/shared/props/rocks/"
## Kind -> median longest side in metres (the void is 1.5 m tall).
const SIZES := {
	"rock_small": 0.6,
	"rock_medium": 1.2,
	"rock_large": 2.2,
	"rock_huge": 4.0,
	"rock_sharp": 1.5,
	"rock_slanted": 2.6,
	"rock_layered": 1.8,
	"rock_flat_layered": 1.8,
}
## Kinds too low to bump into: drawn only, no collision, grass grows round them.
const DECORATION := ["rock_small"]


func _initialize() -> void:
	var by_kind := {}
	for file in DirAccess.get_files_at(MODELS):
		if not file.ends_with(".glb"):
			continue
		var kind := file.get_basename().rsplit("_v", true, 1)[0]
		if not SIZES.has(kind):
			push_warning("no size for %s, skipped" % file)
			continue
		by_kind.get_or_add(kind, []).append(file)
	var built := 0
	for kind: String in by_kind:
		var boxes := {}
		var longest: Array[float] = []
		for file: String in by_kind[kind]:
			var box := _model_aabb(load(MODELS + file) as PackedScene)
			boxes[file] = box
			longest.append(box.get_longest_axis_size())
		longest.sort()
		var scale: float = SIZES[kind] / longest[longest.size() / 2]
		for file: String in by_kind[kind]:
			if _build(file, boxes[file], scale, kind not in DECORATION) == OK:
				built += 1
	print("built %d rock props" % built)
	quit()


## Bounds of every mesh in the model, in the model's own space.
func _model_aabb(scene: PackedScene) -> AABB:
	var model := scene.instantiate() as Node3D
	var box := AABB()
	var first := true
	for mesh_instance: MeshInstance3D in _meshes(model):
		var b := _transform_in(model, mesh_instance) * mesh_instance.get_aabb()
		box = b if first else box.merge(b)
		first = false
	model.free()
	return box


func _build(file: String, box: AABB, scale: float, solid: bool) -> Error:
	var scene := load(MODELS + file) as PackedScene
	var root := StaticBody3D.new()
	root.name = file.get_basename().to_pascal_case()
	if solid:
		root.add_to_group(&"grass_blocker", true)
	var model := scene.instantiate() as Node3D
	model.name = "Model"
	var centre := box.get_center()
	model.transform = Transform3D(
		Basis.from_scale(Vector3.ONE * scale),
		Vector3(-centre.x, -box.position.y, -centre.z) * scale
	)
	root.add_child(model)
	model.owner = root
	if solid:
		_add_collision(root, model)
	var packed := PackedScene.new()
	packed.pack(root)
	var path := OUT + file.get_basename() + ".tscn"
	var err := ResourceSaver.save(packed, path)
	print("%s  size %s  %s" % [path, (box.size * scale).snapped(Vector3.ONE * 0.01), error_string(err)])
	root.free()
	return err


## One convex hull around every mesh, in the prop's space.
func _add_collision(root: Node3D, model: Node3D) -> void:
	var points := PackedVector3Array()
	for mesh_instance: MeshInstance3D in _meshes(model):
		var to_root := model.transform * _transform_in(model, mesh_instance)
		var hull := mesh_instance.mesh.create_convex_shape(true, true) as ConvexPolygonShape3D
		for p in hull.points:
			points.append(to_root * p)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var collision := CollisionShape3D.new()
	collision.name = "Collision"
	collision.shape = shape
	root.add_child(collision)
	collision.owner = root


func _meshes(node: Node) -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		found.append(node)
	for child in node.get_children():
		found.append_array(_meshes(child))
	return found


## node's transform relative to ancestor.
func _transform_in(ancestor: Node3D, node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n := node
	while n != ancestor:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t
