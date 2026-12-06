class_name GrassField
extends MeshInstance3D
## Pixel-art grass over a rectangle of ground, drawn as one shared mesh.
##
## Approach (after the Goblington devlog; details inferred, see the research
## doc): every blade tuft is a quad whose 4 corners sit on one root point, so
## the mesh is just a list of roots. grass.gdshader spreads the corners into a
## camera-facing tuft and reads small data textures to decide what grows:
## - density map: 6 levels (0, 1/5 ... 1). A blade shows when its random rank
##   is below the density. Built from [member base_density] and noise, then
##   cleared under nodes in the [member blocker_group] group (crates).
## - trample map: characters in [member trampler_group] stamp it as they
##   walk; it fades back over [member trample_recovery_time] seconds.
## Wind sways blade tops; every offset snaps to the sprite pixel grid.
## Path and snow maps from the devlog are not built yet.

## Ground area covered, in metres, centred on this node.
@export var size: Vector2 = Vector2(40.0, 40.0)
## Blade tufts per square metre at full density.
@export var blades_per_square_metre: float = 6.0
@export var random_seed: int = 1
## Density map texels per metre.
@export var map_resolution: float = 2.0

@export_group("Density")
## Density everywhere before noise, 0..1. Snapped to 6 levels.
@export_range(0.0, 1.0) var base_density: float = 1.0
## How much noise thins the grass into patches, 0..1.
@export_range(0.0, 1.0) var patchiness: float = 0.4
## Nodes in this group clear the grass under their box collision shapes.
@export var blocker_group: StringName = &"grass_blocker"

@export_group("Trampling")
## Nodes in this group flatten grass where they stand.
@export var trampler_group: StringName = &"grass_trampler"
@export var trample_radius: float = 0.3
## Seconds for flattened grass to stand back up.
@export var trample_recovery_time: float = 1.5
## Seconds between trample map updates.
@export var trample_interval: float = 0.05

@export_group("Look")
## Tuft atlas (variants side by side). Null = a generated placeholder.
@export var blade_atlas: Texture2D
@export var atlas_variants: int = 4
## Sprite pixel size in metres; keep equal to the characters' pixel size.
@export var pixel_size: float = 0.06
## Tuft cell in sprite pixels (width, height).
@export var blade_pixels: Vector2i = Vector2i(8, 10)

const LEVELS := 5.0

var density_image: Image
var trample_image: Image
var _density_texture: ImageTexture
var _trample_texture: ImageTexture
var _trample_timer: float = 0.0
var _material: ShaderMaterial


func _ready() -> void:
	add_to_group(&"grass_field")
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rebuild()


func _physics_process(delta: float) -> void:
	_trample_timer += delta
	if _trample_timer < trample_interval:
		return
	var step := _trample_timer
	_trample_timer = 0.0
	decay_trample(step)
	for node in get_tree().get_nodes_in_group(trampler_group):
		if node is Node3D:
			stamp_trample((node as Node3D).global_position)
	_trample_texture.update(trample_image)


## Builds mesh, maps and material from the exported settings.
func rebuild() -> void:
	mesh = build_mesh()
	custom_aabb = get_blade_aabb()
	density_image = build_density_image()
	if is_inside_tree():
		clear_under_blockers()
	trample_image = Image.create(get_map_size().x, get_map_size().y, false, Image.FORMAT_R8)
	_density_texture = ImageTexture.create_from_image(density_image)
	_trample_texture = ImageTexture.create_from_image(trample_image)
	_material = ShaderMaterial.new()
	_material.shader = preload("res://worlds/shared/grass/grass.gdshader")
	_material.set_shader_parameter(
		&"blade_atlas", blade_atlas if blade_atlas != null else build_placeholder_atlas()
	)
	_material.set_shader_parameter(&"atlas_variants", atlas_variants)
	_material.set_shader_parameter(&"density_map", _density_texture)
	_material.set_shader_parameter(&"trample_map", _trample_texture)
	_material.set_shader_parameter(&"wind_noise", _build_wind_noise())
	_material.set_shader_parameter(&"pixels_per_metre", 1.0 / pixel_size)
	_material.set_shader_parameter(&"blade_size", Vector2(blade_pixels) * pixel_size)
	_update_map_rect()
	material_override = _material


## Number of tufts the mesh holds.
func get_blade_count() -> int:
	return int(round(size.x * size.y * blades_per_square_metre))


func get_map_size() -> Vector2i:
	return Vector2i(
		maxi(1, int(ceil(size.x * map_resolution))), maxi(1, int(ceil(size.y * map_resolution)))
	)


## Generous bounds: corners all start on the ground, so without this Godot
## would cull the grass at screen edges (the devlog's invisible grass bug).
func get_blade_aabb() -> AABB:
	var height := blade_pixels.y * pixel_size * 3.0 + 1.0
	return AABB(
		Vector3(-size.x / 2.0 - 1.0, -0.5, -size.y / 2.0 - 1.0),
		Vector3(size.x + 2.0, height + 0.5, size.y + 2.0)
	)


## One quad per tuft, all four corners at the root. COLOR: r = density rank,
## g = atlas variant, b = height jitter.
func build_mesh() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed
	var count := get_blade_count()
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	vertices.resize(count * 4)
	uvs.resize(count * 4)
	colors.resize(count * 4)
	indices.resize(count * 6)
	var corners := [Vector2(0, 1), Vector2(1, 1), Vector2(0, 0), Vector2(1, 0)]
	for i in count:
		var root := Vector3(
			rng.randf_range(-size.x, size.x) / 2.0, 0.0, rng.randf_range(-size.y, size.y) / 2.0
		)
		var color := Color(rng.randf(), rng.randf(), rng.randf(), 1.0)
		for c in 4:
			vertices[i * 4 + c] = root
			uvs[i * 4 + c] = corners[c]
			colors[i * 4 + c] = color
		var v := i * 4
		var t := i * 6
		indices[t] = v
		indices[t + 1] = v + 1
		indices[t + 2] = v + 2
		indices[t + 3] = v + 2
		indices[t + 4] = v + 1
		indices[t + 5] = v + 3
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	if count > 0:
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result


static func quantize_density(value: float) -> float:
	return clampf(roundf(value * LEVELS) / LEVELS, 0.0, 1.0)


func build_density_image() -> Image:
	var map_size := get_map_size()
	var image := Image.create(map_size.x, map_size.y, false, Image.FORMAT_R8)
	var noise := FastNoiseLite.new()
	noise.seed = random_seed
	noise.frequency = 0.08
	for y in map_size.y:
		for x in map_size.x:
			var n := noise.get_noise_2d(x / map_resolution, y / map_resolution) * 0.5 + 0.5
			var d := quantize_density(base_density * (1.0 - patchiness * n))
			image.set_pixel(x, y, Color(d, 0, 0))
	return image


## World XZ to density/trample map pixel.
func world_to_map(world: Vector3) -> Vector2i:
	var local := to_local(world) if is_inside_tree() else world
	return Vector2i(
		floori((local.x + size.x / 2.0) * map_resolution),
		floori((local.z + size.y / 2.0) * map_resolution)
	)


func get_density_at(world: Vector3) -> float:
	var p := world_to_map(world)
	if not Rect2i(Vector2i.ZERO, get_map_size()).has_point(p):
		return 0.0
	return density_image.get_pixel(p.x, p.y).r


## Sets density 0 under a world-space box footprint (centre + XZ size).
func clear_area(world_center: Vector3, footprint: Vector2) -> void:
	var a := world_to_map(world_center - Vector3(footprint.x, 0.0, footprint.y) / 2.0)
	var b := world_to_map(world_center + Vector3(footprint.x, 0.0, footprint.y) / 2.0)
	for y in range(maxi(a.y, 0), mini(b.y + 1, density_image.get_height())):
		for x in range(maxi(a.x, 0), mini(b.x + 1, density_image.get_width())):
			density_image.set_pixel(x, y, Color(0, 0, 0))
	if _density_texture != null:
		_density_texture.update(density_image)


func clear_under_blockers() -> void:
	for node in get_tree().get_nodes_in_group(blocker_group):
		for child in node.get_children():
			var shape := child as CollisionShape3D
			if shape == null or shape.shape == null:
				continue
			if shape.shape is BoxShape3D:
				var box := shape.shape as BoxShape3D
				clear_area(shape.global_position, Vector2(box.size.x, box.size.z))
			elif shape.shape is ConvexPolygonShape3D:
				# Rocks: the hull's footprint on the ground.
				var points := (shape.shape as ConvexPolygonShape3D).points
				if points.is_empty():
					continue
				var bounds := AABB(points[0], Vector3.ZERO)
				for point in points:
					bounds = bounds.expand(point)
				bounds = shape.global_transform * bounds
				clear_area(bounds.get_center(), Vector2(bounds.size.x, bounds.size.z))


func get_trample_at(world: Vector3) -> float:
	var p := world_to_map(world)
	if not Rect2i(Vector2i.ZERO, get_map_size()).has_point(p):
		return 0.0
	return trample_image.get_pixel(p.x, p.y).r


## Flattens a disc of [member trample_radius] around [param world].
func stamp_trample(world: Vector3) -> void:
	var centre := world_to_map(world)
	var r := int(ceil(trample_radius * map_resolution))
	for y in range(centre.y - r, centre.y + r + 1):
		for x in range(centre.x - r, centre.x + r + 1):
			if x < 0 or y < 0 or x >= trample_image.get_width() or y >= trample_image.get_height():
				continue
			if (
				Vector2(x - centre.x, y - centre.y).length()
				<= trample_radius * map_resolution + 0.5
			):
				trample_image.set_pixel(x, y, Color(1, 0, 0))


## Flattens the grass inside a ring sector: within [param radius] of
## [param origin] and [param arc_degrees] wide around [param aim] (a sword
## swing's hit area).
func stamp_trample_sector(origin: Vector3, aim: Vector3, radius: float, arc_degrees: float) -> void:
	var texel := 1.0 / map_resolution
	var reach := radius + texel / 2.0
	var a := world_to_map(origin - Vector3(reach, 0.0, reach))
	var b := world_to_map(origin + Vector3(reach, 0.0, reach))
	for y in range(maxi(a.y, 0), mini(b.y + 1, trample_image.get_height())):
		for x in range(maxi(a.x, 0), mini(b.x + 1, trample_image.get_width())):
			var centre := map_to_world(Vector2i(x, y))
			var offset := Vector3(centre.x - origin.x, 0.0, centre.z - origin.z)
			if (
				offset.length() <= reach
				and HitboxComponent.is_in_arc(Vector3.ZERO, aim, offset, arc_degrees)
			):
				trample_image.set_pixel(x, y, Color(1, 0, 0))
	if _trample_texture != null:
		_trample_texture.update(trample_image)


## Centre of map pixel [param p] in world space (y = this node's height).
func map_to_world(p: Vector2i) -> Vector3:
	var local := Vector3(
		(p.x + 0.5) / map_resolution - size.x / 2.0,
		0.0,
		(p.y + 0.5) / map_resolution - size.y / 2.0
	)
	return to_global(local) if is_inside_tree() else local


## Lets flattened grass recover by [param delta] seconds.
func decay_trample(delta: float) -> void:
	var amount := delta / maxf(trample_recovery_time, 0.001)
	var data := trample_image.get_data()
	var drop := int(ceil(amount * 255.0))
	var changed := false
	for i in data.size():
		if data[i] > 0:
			data[i] = maxi(data[i] - drop, 0)
			changed = true
	if changed:
		trample_image.set_data(
			trample_image.get_width(), trample_image.get_height(), false, Image.FORMAT_R8, data
		)


## A tiny generated tuft atlas until real grass art exists.
func build_placeholder_atlas() -> ImageTexture:
	var w := blade_pixels.x
	var h := blade_pixels.y
	var image := Image.create(w * atlas_variants, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 7
	var greens := [
		Color("3d5a2a"), Color("4a6b31"), Color("587a38"), Color("67893f"), Color("344f25")
	]
	for v in atlas_variants:
		var blades := 3 + rng.randi() % 2
		for b in blades:
			var x := rng.randi_range(1, w - 2)
			var tall := rng.randi_range(int(h * 0.5), h)
			var lean := rng.randi_range(-1, 1)
			for y in tall:
				var px := clampi(x + (lean if y > tall * 0.6 else 0), 0, w - 1)
				var shade: Color = greens[clampi(
					int(float(y) / tall * 3.0) + rng.randi() % 2, 0, greens.size() - 1
				)]
				image.set_pixel(v * w + px, h - 1 - y, shade)
	return ImageTexture.create_from_image(image)


func _update_map_rect() -> void:
	var corner := (
		global_position - Vector3(size.x, 0.0, size.y) / 2.0
		if is_inside_tree()
		else -Vector3(size.x, 0.0, size.y) / 2.0
	)
	_material.set_shader_parameter(
		&"map_rect", Vector4(corner.x, corner.z, 1.0 / size.x, 1.0 / size.y)
	)


func _build_wind_noise() -> NoiseTexture2D:
	var tex := NoiseTexture2D.new()
	tex.width = 128
	tex.height = 128
	tex.seamless = true
	var noise := FastNoiseLite.new()
	noise.seed = random_seed
	noise.frequency = 0.03
	tex.noise = noise
	return tex
