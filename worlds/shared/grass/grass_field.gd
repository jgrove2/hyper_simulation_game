class_name GrassField
extends Node3D
## Streams instanced, wind-driven grass meshes around the active camera.

## Ground area in metres, centred on this node.
@export var size := Vector2(40.0, 40.0)
@export var blades_per_square_metre := 12.0
@export var random_seed := 1
@export var map_resolution := 2.0
@export_range(2.0, 32.0) var chunk_size := 8.0
@export var grass_enabled := true

@export_group("Placement")
@export_range(0.0, 1.0) var base_density := 1.0
@export_range(0.0, 1.0) var patchiness := 0.4
@export var surfaces: Array[GrassSurface] = []
@export var blocker_group: StringName = &"grass_blocker"

@export_group("Trampling")
@export var trampler_group: StringName = &"grass_trampler"
@export var trample_radius := 0.3
@export var trample_recovery_time := 1.5
@export var trample_interval := 0.05

@export_group("Look")
@export var blade_size := Vector2(0.58, 0.56)

@export_group("Range")
## Camera distance in metres where the last tufts fade out. Chunks stream in
## within it. 0 draws every chunk at full density.
@export var draw_distance := 48.0
## Camera distance in metres where the grass has thinned to far_density.
## Tufts are drawn at full density inside 40 % of it.
@export var detail_distance := 24.0
## Share of the tufts that remain from detail_distance out to the faded edge.
## The shader widens the ones that remain so the far field still reads as grass.
@export_range(0.05, 1.0) var far_density := 0.5
## Share of draw_distance over which the far field fades out.
@export_range(0.05, 0.9) var edge_fade := 0.2

@export_group("Wind")
## Metres a gust covers along the wind. Larger means broader, softer waves.
@export var wind_wavelength := 9.0
## Metres per second that gusts travel across the field.
@export var wind_speed := 1.1
## How far a full gust bends the tips, in metres per metre of blade height.
@export var wind_strength := 0.24
## Gust direction across the ground (XZ).
@export var wind_direction := Vector2(0.94, -0.34)

class Chunk:
	var node: MultiMeshInstance3D
	var trample: Image
	var texture: ImageTexture
	var active_texels: Dictionary[Vector2i, int] = {}

const LEVELS := 5.0
const WIND_REACH := 0.25
## Widest a thinned far tuft grows (grass.gdshader MAX_SPREAD).
const MAX_SPREAD := 1.7
const CHUNKS_PER_FRAME := 2
## Chunks just outside the view are built after the visible ones, ready for a turn.
const FRUSTUM_MARGIN := 2.0
const DENSITY_STEPS := 8

var density_image: Image
var _chunks: Dictionary[Vector2i, Chunk] = {}
var _active_chunks: Dictionary[Vector2i, Chunk] = {}
var _dirty_chunks: Dictionary[Vector2i, Chunk] = {}
var _surface_nodes: Array[MeshInstance3D] = []
var _material: ShaderMaterial
var _tuft_mesh: ArrayMesh
var _height_noise: FastNoiseLite
var _visited_chunks: Dictionary[Vector2i, bool] = {}
var _chunk_texels: int
var _trample_timer := 0.0


func _ready() -> void:
	add_to_group(&"grass_field")
	rebuild()


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and draw_distance > 0.0:
		_update_visible_chunks(camera.global_position, CHUNKS_PER_FRAME, camera.get_frustum())


func _physics_process(delta: float) -> void:
	_trample_timer += delta
	if _trample_timer < trample_interval:
		return
	var step := _trample_timer
	_trample_timer = 0.0
	decay_trample(step)
	for node in get_tree().get_nodes_in_group(trampler_group):
		if node is Node3D:
			stamp_trample(node.global_position)
	for chunk in _dirty_chunks.values():
		chunk.texture.update(chunk.trample)
	_dirty_chunks.clear()


func rebuild() -> void:
	for chunk in _chunks.values():
		chunk.node.free()
	_chunks.clear()
	_visited_chunks.clear()
	_active_chunks.clear()
	_dirty_chunks.clear()
	_trample_timer = 0.0
	_build_surfaces()
	_chunk_texels = maxi(1, roundi(chunk_size * map_resolution))
	density_image = build_density_image()
	clear_under_blockers()
	set_physics_process(grass_enabled and blades_per_square_metre > 0.0)
	set_process(is_physics_processing())
	if not is_physics_processing():
		return

	_material = ShaderMaterial.new()
	_material.shader = preload("res://worlds/shared/grass/grass.gdshader")
	_material.set_shader_parameter(&"draw_distance", draw_distance)
	_material.set_shader_parameter(&"detail_distance", detail_distance)
	_material.set_shader_parameter(&"far_density", far_density)
	_material.set_shader_parameter(&"edge_fade", edge_fade)
	_material.set_shader_parameter(&"wind_wavelength", wind_wavelength)
	_material.set_shader_parameter(&"wind_speed", wind_speed)
	_material.set_shader_parameter(&"wind_strength", wind_strength)
	_material.set_shader_parameter(&"wind_direction", wind_direction.normalized())
	# One smooth gust shape per texture tile: three or four soft blobs across it.
	var wind := NoiseTexture2D.new()
	wind.width = 128
	wind.height = 128
	wind.seamless = true
	var noise := FastNoiseLite.new()
	noise.seed = random_seed
	noise.frequency = 0.022
	noise.fractal_octaves = 2
	wind.noise = noise
	_material.set_shader_parameter(&"wind_noise", wind)

	_height_noise = FastNoiseLite.new()
	_height_noise.seed = random_seed + 11
	_height_noise.frequency = 0.82
	_tuft_mesh = _build_tuft_mesh()
	if draw_distance <= 0.0 or size.length() <= 2.0 * draw_distance:
		# A field that fits in the view range is built whole, so nothing pops in
		# on the first frames. Headless callers also get grass without a camera.
		var last := _chunk_at(get_map_size() - Vector2i.ONE)
		for y in last.y + 1:
			for x in last.x + 1:
				_refresh_chunk(Vector2i(x, y))
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera and draw_distance > 0.0:
		_update_visible_chunks(camera.global_position, CHUNKS_PER_FRAME, camera.get_frustum())


## Share of tufts drawn at a camera distance. The grass shader uses the same curve.
func density_at_distance(distance: float) -> float:
	if draw_distance <= 0.0:
		return 1.0
	var detail := minf(detail_distance, draw_distance)
	var near := 1.0 - (1.0 - far_density) * smoothstep(detail * 0.4, detail, distance)
	var fade_start := draw_distance * (1.0 - edge_fade)
	return near * (1.0 - smoothstep(fade_start, draw_distance, distance))


func get_map_size() -> Vector2i:
	return Vector2i(
		maxi(1, ceili(size.x * map_resolution)), maxi(1, ceili(size.y * map_resolution))
	)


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
			var density := quantize_density(base_density * (1.0 - patchiness * n))
			image.set_pixel(x, y, Color(density, 0, 0))
	for surface in surfaces:
		if surface == null or surface.outline.size() < 3:
			continue
		# Give leaning tufts room before the visible edge. Cover the whole texel as well.
		var margin := blade_size.x * 0.62 + WIND_REACH + 0.71 / map_resolution
		for expanded in Geometry2D.offset_polygon(surface.outline, margin):
			var bounds := Rect2(expanded[0], Vector2.ZERO)
			for point in expanded:
				bounds = bounds.expand(point)
			var start := _local_to_map(bounds.position).max(Vector2i.ZERO)
			var end := (_local_to_map(bounds.end) + Vector2i.ONE).min(map_size)
			for y in range(start.y, end.y):
				for x in range(start.x, end.x):
					var centre := _map_to_local(Vector2(x + 0.5, y + 0.5))
					if Geometry2D.is_point_in_polygon(centre, expanded):
						image.set_pixel(x, y, Color.BLACK)
	return image


func _build_surfaces() -> void:
	for node in _surface_nodes:
		node.free()
	_surface_nodes.clear()
	for surface in surfaces:
		if surface == null or surface.outline.size() < 3:
			continue
		var indices := Geometry2D.triangulate_polygon(surface.outline)
		if indices.is_empty():
			continue
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		for point in surface.outline:
			vertices.append(Vector3(point.x, 0.006 + _surface_nodes.size() * 0.001, point.y))
			normals.append(Vector3.UP)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		var patch := MeshInstance3D.new()
		var patch_mesh := ArrayMesh.new()
		patch_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		patch.mesh = patch_mesh
		var material := ShaderMaterial.new()
		material.shader = preload("res://worlds/shared/grass/ground.gdshader")
		material.set_shader_parameter(&"surface_type", surface.surface + 1)
		patch.material_override = material
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(patch)
		_surface_nodes.append(patch)


## Streams chunks within draw_distance of the camera. Chunks in the view frustum
## are built first; the renderer culls the rest by each chunk's AABB.
func _update_visible_chunks(
	camera_position: Vector3, build_budget: int = CHUNKS_PER_FRAME, frustum: Array[Plane] = []
) -> void:
	var local := to_local(camera_position)
	var position_xz := Vector2(local.x, local.z)
	var radius := Vector2.ONE * (draw_distance + 2.0)
	var first := _chunk_at(_local_to_map(position_xz - radius)).max(Vector2i.ZERO)
	var last := _chunk_at(_local_to_map(position_xz + radius)).min(
		_chunk_at(get_map_size() - Vector2i.ONE)
	)
	var visit := Rect2i(first, last - first + Vector2i.ONE)
	for key in _visited_chunks.keys():
		# Keep any recovering footprints until their trample texture has cleared.
		if visit.has_point(key):
			continue
		if _active_chunks.has(key):
			_chunks[key].node.multimesh.visible_instance_count = 0
		else:
			_remove_chunk(key)
			_visited_chunks.erase(key)

	var pending: Array[Vector2i] = []
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var key := Vector2i(x, y)
			if not _visited_chunks.has(key):
				pending.append(key)
	if not pending.is_empty():
		var camera_chunk := _chunk_at(_local_to_map(position_xz))
		var priority := func(key: Vector2i) -> float:
			var distance := float((key - camera_chunk).length_squared())
			return distance if _chunk_in_frustum(key, frustum) else distance + 1.0e6
		pending.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return priority.call(a) < priority.call(b)
		)
		for i in mini(pending.size(), build_budget):
			_refresh_chunk(pending[i])

	for key in _chunks:
		if not visit.has_point(key):
			continue
		var chunk := _chunks[key]
		var bounds := chunk.node.custom_aabb
		var nearest := local.clamp(bounds.position, bounds.end)
		var fraction := density_at_distance(local.distance_to(nearest))
		# Submit ranks in steps; the shader fills in the transitions per tuft.
		var band := ceilf(fraction * DENSITY_STEPS) / DENSITY_STEPS
		var instances := chunk.node.multimesh
		var count := ceili(instances.instance_count * band)
		if instances.visible_instance_count != count:
			instances.visible_instance_count = count


## Whether a chunk's ground rectangle is within the frustum, with a margin.
## An empty frustum counts every chunk as visible.
func _chunk_in_frustum(key: Vector2i, frustum: Array[Plane]) -> bool:
	if frustum.is_empty():
		return true
	var origin := key * _chunk_texels
	var start := _map_to_local(Vector2(origin)) - Vector2.ONE * FRUSTUM_MARGIN
	var end := _map_to_local(Vector2(origin + Vector2i.ONE * _chunk_texels)) + Vector2.ONE * FRUSTUM_MARGIN
	var height := blade_size.y * 1.3
	for plane in frustum:
		var inside := false
		for corner in 8:
			var point := to_global(Vector3(
				end.x if corner & 1 else start.x,
				height if corner & 2 else 0.0,
				end.y if corner & 4 else start.y
			))
			if not plane.is_point_over(point):
				inside = true
				break
		if not inside:
			return false
	return true


func _remove_chunk(key: Vector2i) -> void:
	var chunk: Chunk = _chunks.get(key)
	if chunk:
		chunk.node.free()
		_chunks.erase(key)
		_active_chunks.erase(key)
		_dirty_chunks.erase(key)


func _refresh_chunk(key: Vector2i) -> void:
	_visited_chunks[key] = true
	var origin := key * _chunk_texels
	var dimensions := (get_map_size() - origin).min(Vector2i.ONE * _chunk_texels)
	var start := _map_to_local(Vector2(origin))
	var end := _map_to_local(Vector2(origin + dimensions)).min(size * 0.5)
	var instances := _build_instances(start, end, origin, dimensions, key)
	if instances.instance_count == 0:
		_remove_chunk(key)
		return

	var chunk: Chunk = _chunks.get(key)
	if not chunk:
		chunk = Chunk.new()
		chunk.trample = Image.create(dimensions.x, dimensions.y, false, Image.FORMAT_R8)
		chunk.texture = ImageTexture.create_from_image(chunk.trample)
		var material := _material.duplicate() as ShaderMaterial
		material.set_shader_parameter(&"trample_map", chunk.texture)
		chunk.node = MultiMeshInstance3D.new()
		chunk.node.material_override = material
		chunk.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var margin := blade_size.x * 0.62 * MAX_SPREAD + WIND_REACH
		chunk.node.custom_aabb = AABB(
			Vector3(start.x - margin, 0.0, start.y - margin),
			Vector3(end.x - start.x + margin * 2.0, blade_size.y * 1.3,
				end.y - start.y + margin * 2.0)
		)
		add_child(chunk.node)
		_chunks[key] = chunk
	chunk.node.multimesh = instances


func _build_instances(
	start: Vector2, end: Vector2, origin: Vector2i, dimensions: Vector2i, key: Vector2i
) -> MultiMesh:
	var placements := _get_placements(start, end, origin, dimensions, key)

	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.use_custom_data = true
	instances.mesh = _tuft_mesh
	instances.instance_count = placements.size()
	for i in placements.size():
		var placement := placements[i]
		var root := Vector2(placement.x, placement.y)
		var noise := _height_noise.get_noise_2dv(root) * 0.5 + 0.5
		var height := lerpf(0.42, 1.26, smoothstep(0.18, 0.82, noise))
		var scale := Vector3(blade_size.x, blade_size.y * height, blade_size.x)
		var basis := Basis(Vector3.UP, placement.z).scaled(scale)
		instances.set_instance_transform(i, Transform3D(basis, Vector3(root.x, 0.0, root.y)))
		var uv := ((root + size * 0.5) * map_resolution - Vector2(origin)) / Vector2(dimensions)
		# A prefix of the seeded scatter is already a spatially uniform subset.
		var rank := (i + 0.5) / placements.size()
		instances.set_instance_custom_data(i, Color(uv.x, uv.y, rank, noise))
	return instances


func _get_placements(
	start: Vector2, end: Vector2, origin: Vector2i, dimensions: Vector2i, key: Vector2i
) -> Array[Vector3]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, random_seed))
	var placements: Array[Vector3] = []
	var extent := end - start
	var candidates := roundi(extent.x * extent.y * blades_per_square_metre)
	var last_pixel := origin + dimensions - Vector2i.ONE
	for i in candidates:
		var root := Vector2(rng.randf_range(start.x, end.x), rng.randf_range(start.y, end.y))
		var density_rank := rng.randf()
		var angle := rng.randf_range(0.0, TAU)
		var pixel := _local_to_map(root).clamp(origin, last_pixel)
		if density_rank < density_image.get_pixelv(pixel).r:
			placements.append(Vector3(root.x, root.y, angle))
	return placements


## Five curved ribbons share one opaque mesh. Wider shoulders narrow to pointed tips.
func _build_tuft_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var distant := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = random_seed + 29
	for blade in 5:
		var angle := blade * TAU / 5.0 + rng.randf_range(-0.32, 0.32)
		var direction := Vector3(sin(angle), 0.0, cos(angle))
		var right := Vector3(direction.z, 0.0, -direction.x)
		var root := direction * rng.randf_range(0.035, 0.16)
		var height := rng.randf_range(0.62, 0.99)
		var lean := rng.randf_range(0.23, 0.39)
		var width := rng.randf_range(0.095, 0.16)
		var middle := root + direction * lean * 0.26 + Vector3.UP * height * 0.47
		var tip := root + direction * lean + Vector3.UP * height
		var index := vertices.size()
		vertices.append_array([
			root - right * width * 0.20, root + right * width * 0.20,
			middle - right * width * 0.5, middle + right * width * 0.5, tip
		])
		normals.append_array([direction, direction, direction, direction, direction])
		uvs.append_array([Vector2.ZERO, Vector2.ZERO, Vector2(0, 0.47),
			Vector2(0, 0.47), Vector2(0, 1)])
		indices.append_array([index, index + 1, index + 2, index + 2,
			index + 1, index + 3, index + 2, index + 3, index + 4])
		if blade < 3:
			distant.append_array([index, index + 3, index + 4])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {0.015: distant})
	return mesh


func _chunk_at(pixel: Vector2i) -> Vector2i:
	return Vector2i((Vector2(pixel) / float(_chunk_texels)).floor())


func _local_to_map(point: Vector2) -> Vector2i:
	return Vector2i(((point + size * 0.5) * map_resolution).floor())


func _map_to_local(point: Vector2) -> Vector2:
	return point / map_resolution - size * 0.5


func world_to_map(world: Vector3) -> Vector2i:
	var local := to_local(world) if is_inside_tree() else world
	return _local_to_map(Vector2(local.x, local.z))


func map_to_world(pixel: Vector2i) -> Vector3:
	var centre := _map_to_local(Vector2(pixel) + Vector2(0.5, 0.5))
	var local := Vector3(centre.x, 0.0, centre.y)
	return to_global(local) if is_inside_tree() else local


func get_density_at(world: Vector3) -> float:
	var pixel := world_to_map(world)
	if not Rect2i(Vector2i.ZERO, get_map_size()).has_point(pixel):
		return 0.0
	return density_image.get_pixelv(pixel).r


## Clears a world-space box footprint and refreshes the affected chunks.
func clear_area(world_center: Vector3, footprint: Vector2) -> void:
	var half := Vector3(footprint.x, 0.0, footprint.y) * 0.5
	var first := world_to_map(world_center - half)
	var last := world_to_map(world_center + half)
	var area := Rect2i(first, last - first + Vector2i.ONE)
	area = area.intersection(Rect2i(Vector2i.ZERO, get_map_size()))
	if not area.has_area():
		return
	density_image.fill_rect(area, Color.BLACK)
	var first_chunk := _chunk_at(area.position)
	var last_chunk := _chunk_at(area.end - Vector2i.ONE)
	for y in range(first_chunk.y, last_chunk.y + 1):
		for x in range(first_chunk.x, last_chunk.x + 1):
			var key := Vector2i(x, y)
			if _chunks.has(key):
				_refresh_chunk(key)


func clear_under_blockers() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(blocker_group):
		for child in node.get_children():
			var collider := child as CollisionShape3D
			if collider == null or collider.shape == null or collider.disabled:
				continue
			var bounds: AABB
			if collider.shape is BoxShape3D:
				var box_size: Vector3 = collider.shape.size
				bounds = AABB(-box_size * 0.5, box_size)
			elif collider.shape is ConvexPolygonShape3D:
				var points: PackedVector3Array = collider.shape.points
				if points.is_empty():
					continue
				bounds = AABB(points[0], Vector3.ZERO)
				for point in points:
					bounds = bounds.expand(point)
			else:
				continue
			bounds = collider.global_transform * bounds
			clear_area(bounds.get_center(), Vector2(bounds.size.x, bounds.size.z))


func get_trample_at(world: Vector3) -> float:
	var pixel := world_to_map(world)
	var key := _chunk_at(pixel)
	var chunk: Chunk = _chunks.get(key)
	if not chunk:
		return 0.0
	return float(chunk.active_texels.get(pixel - key * _chunk_texels, 0)) / 255.0


func _stamp_pixel(pixel: Vector2i) -> void:
	if not Rect2i(Vector2i.ZERO, get_map_size()).has_point(pixel) or density_image.get_pixelv(pixel).r == 0.0:
		return
	var key := _chunk_at(pixel)
	var chunk: Chunk = _chunks.get(key)
	if not chunk:
		return
	var local_pixel := pixel - key * _chunk_texels
	chunk.active_texels[local_pixel] = 255
	chunk.trample.set_pixelv(local_pixel, Color.RED)
	_active_chunks[key] = chunk
	_dirty_chunks[key] = chunk


func stamp_trample(world: Vector3) -> void:
	var centre := world_to_map(world)
	var reach := trample_radius * map_resolution + 0.5
	var r := ceili(reach)
	for y in range(centre.y - r, centre.y + r + 1):
		for x in range(centre.x - r, centre.x + r + 1):
			var pixel := Vector2i(x, y)
			if (pixel - centre).length_squared() <= reach * reach:
				_stamp_pixel(pixel)


## Flattens a swing's hit area. Changed textures are uploaded at the next trample tick.
func stamp_trample_sector(origin: Vector3, aim: Vector3, radius: float, arc_degrees: float) -> void:
	var reach := radius + 0.5 / map_resolution
	var a := world_to_map(origin - Vector3(reach, 0.0, reach)).max(Vector2i.ZERO)
	var b := world_to_map(origin + Vector3(reach, 0.0, reach)).min(get_map_size() - Vector2i.ONE)
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var pixel := Vector2i(x, y)
			var offset := map_to_world(pixel) - origin
			offset.y = 0.0
			if offset.length_squared() <= reach * reach and HitboxComponent.is_in_arc(
				Vector3.ZERO, aim, offset, arc_degrees
			):
				_stamp_pixel(pixel)


func decay_trample(delta: float) -> void:
	var drop := ceili(delta * 255.0 / maxf(trample_recovery_time, 0.001))
	if drop <= 0:
		return
	for key in _active_chunks.keys():
		var chunk := _active_chunks[key]
		for pixel in chunk.active_texels.keys():
			var strength := maxi(0, chunk.active_texels[pixel] - drop)
			chunk.trample.set_pixelv(pixel, Color(float(strength) / 255.0, 0.0, 0.0))
			if strength == 0:
				chunk.active_texels.erase(pixel)
			else:
				chunk.active_texels[pixel] = strength
		if chunk.active_texels.is_empty():
			_active_chunks.erase(key)
		_dirty_chunks[key] = chunk
