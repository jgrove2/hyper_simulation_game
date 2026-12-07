@tool
class_name Arena
extends Node3D
## A round patch of bare ground in a level, edged with stones and named on a
## floating sign. Whatever goes in it (spawners, pickups, props) is placed
## under it as children, so filling an empty arena is dropping a Spawner on it.
##
## The ground itself is a [GrassSurface] circle that it hands to
## [member grass_field] before that builds its grass, so the patch is drawn
## and kept clear of tufts. The curb stones are decoration only: no collision,
## no navigation.

## Name shown on the sign. Empty = no sign.
@export var title: String = "":
	set(value):
		title = value
		_rebuild_if_ready()
## Radius of the bare ground, metres.
@export_range(1.0, 50.0, 0.1, "or_greater", "suffix:m") var radius: float = 7.0:
	set(value):
		radius = value
		_rebuild_if_ready()
## What the ground looks like.
@export var ground: GrassSurface.Surface = GrassSurface.Surface.DIRT
## The level's grass. Gets this arena's ground as one of its surfaces.
@export var grass_field: GrassField

@export_group("Curb")
## Stones laid around the edge; each picks one at random.
@export var curb_models: Array[PackedScene] = []:
	set(value):
		curb_models = value
		_rebuild_if_ready()
## Metres between curb stones.
@export_range(0.2, 5.0, 0.05) var curb_spacing: float = 0.75:
	set(value):
		curb_spacing = value
		_rebuild_if_ready()
## Longest side of a curb stone, picked between these two.
@export var curb_size_range: Vector2 = Vector2(0.35, 0.6):
	set(value):
		curb_size_range = value
		_rebuild_if_ready()

@export_group("Sign")
## Which way, in this node's space, the sign stands from the centre.
@export var sign_direction: Vector3 = Vector3.BACK:
	set(value):
		sign_direction = value
		_rebuild_if_ready()
## Height of the sign's text above the ground, metres.
@export var sign_height: float = 2.4:
	set(value):
		sign_height = value
		_rebuild_if_ready()

## Corners of the ground circle.
const OUTLINE_POINTS := 40

var _decor: Node3D
var _surface: GrassSurface


func _ready() -> void:
	rebuild()
	if not Engine.is_editor_hint():
		_add_ground()


func _rebuild_if_ready() -> void:
	if is_node_ready():
		rebuild()


## The sign's label, or null without a title.
func get_sign() -> Label3D:
	return _decor.get_node_or_null("Sign") as Label3D if _decor else null


## Whether [param world] is on this arena's ground (height ignored).
func contains(world: Vector3) -> bool:
	var offset := (world - global_position) * Vector3(1, 0, 1)
	return offset.length() <= radius


## The ground circle in [param field]'s local XZ space.
func make_surface(field: Node3D) -> GrassSurface:
	var surface := GrassSurface.new()
	surface.surface = ground
	var outline := PackedVector2Array()
	for i in OUTLINE_POINTS:
		var angle := TAU * i / OUTLINE_POINTS
		var world := global_position + Vector3(cos(angle), 0, sin(angle)) * radius
		var local := field.to_local(world) if field.is_inside_tree() else world
		outline.append(Vector2(local.x, local.z))
	surface.outline = outline
	return surface


func rebuild() -> void:
	if _decor:
		remove_child(_decor)
		_decor.free()
	_decor = Node3D.new()
	_decor.name = "Decor"
	add_child(_decor, false, Node.INTERNAL_MODE_FRONT)
	_build_curb()
	_build_sign()


func _add_ground() -> void:
	if grass_field == null or _surface != null:
		return
	_surface = make_surface(grass_field)
	var list := grass_field.surfaces.duplicate()
	list.append(_surface)
	grass_field.surfaces = list
	# Arenas listed before the grass add theirs before it builds; any later
	# one has to make it build again.
	if grass_field.is_node_ready():
		grass_field.rebuild()


func _build_curb() -> void:
	var models := curb_models.filter(func(scene: PackedScene) -> bool: return scene != null)
	if models.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(name)
	var count := maxi(6, roundi(TAU * radius / curb_spacing))
	for i in count:
		var angle := TAU * (i + rng.randf_range(-0.2, 0.2)) / count
		var stone := (models[rng.randi() % models.size()] as PackedScene).instantiate() as Node3D
		var bounds := _bounds(stone)
		var longest := maxf(bounds.get_longest_axis_size(), 0.0001)
		var scale := rng.randf_range(curb_size_range.x, curb_size_range.y) / longest
		stone.transform = Transform3D(
			Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale),
			Vector3(cos(angle) * radius, -bounds.position.y * scale * 0.6, sin(angle) * radius)
		)
		_decor.add_child(stone)


func _build_sign() -> void:
	if title.is_empty():
		return
	var outward := sign_direction * Vector3(1, 0, 1)
	outward = outward.normalized() if outward.length() > 0.001 else Vector3.BACK
	var at := outward * (radius + 0.6)
	var post := MeshInstance3D.new()
	post.name = "Post"
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.06
	post_mesh.bottom_radius = 0.08
	post_mesh.height = sign_height - 0.2
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.36, 0.25, 0.15)
	post_mesh.material = wood
	post.mesh = post_mesh
	post.position = at + Vector3.UP * post_mesh.height * 0.5
	_decor.add_child(post)
	var label := Label3D.new()
	label.name = "Sign"
	label.text = title
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.pixel_size = 0.01
	label.font_size = 64
	label.outline_size = 16
	label.modulate = Color(1.0, 0.94, 0.8)
	label.position = at + Vector3.UP * sign_height
	_decor.add_child(label)


## Combined bounds of every mesh in a model, in its own space.
static func _bounds(model: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for node in [model] + model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var local := mesh_instance.mesh.get_aabb()
		var walk: Node = mesh_instance
		var xform := Transform3D.IDENTITY
		while walk != model and walk is Node3D:
			xform = (walk as Node3D).transform * xform
			walk = walk.get_parent()
		local = xform * local
		result = local if first else result.merge(local)
		first = false
	return result
