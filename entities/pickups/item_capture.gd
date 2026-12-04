class_name ItemCapture
extends Node
## Draws every ItemPickup of a viewport as the pixel art PixelModel makes of
## characters and held weapons, through one shared capture.
##
## The items' models (toon-shaded by [method PixelModel.dress]) stand side by
## side in the cells of a single small SubViewport with its own World3D, seen
## by an orthographic camera at the game camera's angle. Each item in the world
## is a quad showing its cell through pixel_display.gdshader: same texel size,
## snapping and 1-texel outline as a character. The capture is redrawn only
## when an item or the camera's angle changed, so loot lying still costs one
## quad each and no capture at all.
##
## The capture camera never turns: the models and the sun are turned into its
## view instead, which keeps the cells in place.

const DISPLAY_SHADER := preload("res://components/visuals/pixel_display.gdshader")
## Metres per texel: the void creature's (its 2.4 m box over 128 pixels).
const PIXEL_SIZE := 2.4 / 128.0
## Free texels around an item in its cell: the outline and the focus line.
const MARGIN := 7
## Items sort this much nearer to the camera, metres, so the tufts right in
## front of them don't cover them. Small, or they'd show through legs too.
const GRASS_PULL := 0.2
## Cell sides are a multiple of this, so few items ever change the layout.
const CELL_STEP := 16
## Angle used when there is no camera (like PixelModel's).
const FALLBACK_PITCH := deg_to_rad(35.0)

## Viewport instance id -> its ItemCapture.
static var _captures: Dictionary[int, Object] = {}

## Texels per side of a cell, and cells per side of the capture.
var cell_size: int = CELL_STEP
var columns: int = 2

var _viewport: SubViewport
var _camera: Camera3D
var _material: ShaderMaterial
var _sun: DirectionalLight3D
## ItemPickup -> Entry.
var _entries: Dictionary[Node3D, Entry] = {}
var _basis: Basis = Basis(Vector3.RIGHT, -FALLBACK_PITCH)
var _light: Vector3
var _fallback_light: Vector3
var _relayout: bool = true
var _redraws: int = 0


## The capture shared by everything in [param viewport].
static func of(viewport: Viewport) -> ItemCapture:
	var key := viewport.get_instance_id()
	var capture: ItemCapture = _captures[key] if is_instance_valid(_captures.get(key)) else null
	if capture == null:
		capture = ItemCapture.new()
		_captures[key] = capture
		# Deferred: the viewport may be busy adding the scene the item is in.
		viewport.add_child.call_deferred(capture, false, Node.INTERNAL_MODE_BACK)
	return capture


func _init() -> void:
	name = "ItemCapture"
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After the camera has moved.
	process_priority = 1000
	_viewport = SubViewport.new()
	_viewport.name = "Capture"
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.positional_shadow_atlas_size = 0
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.near = 1.0
	_camera.far = 40.0
	_camera.position = Vector3(0, 0, 20)
	_camera.environment = env
	_viewport.add_child(_camera)
	var look := PixelModel.new()
	_material = ShaderMaterial.new()
	_material.shader = DISPLAY_SHADER
	_material.set_shader_parameter(&"outline", look.outline_enabled)
	_material.set_shader_parameter(&"outline_color", look.outline_color)
	_material.set_shader_parameter(&"depth_pull", GRASS_PULL)
	_material.set_shader_parameter(&"image", _viewport.get_texture())
	_fallback_light = look.fallback_light_direction
	look.free()


func _process(_delta: float) -> void:
	update()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for key in _captures.keys():
			if not is_instance_valid(_captures[key]) or _captures[key] == self:
				_captures.erase(key)


## Starts drawing [param pickup]; [param model] is copied into the capture,
## and stays in the world only to cast the shadow. [param radius] is how far
## it reaches from the body's origin. Returns the quad that shows it.
func add(pickup: Node3D, model: Node3D, radius: float) -> MeshInstance3D:
	var entry := Entry.new()
	var look := PixelModel.new()
	# Items stay pixel art: dress the copies for a capture.
	look.pixel_mode = PixelModel.PixelMode.FULL
	entry.pivot = Node3D.new()
	var copy := model.duplicate() as Node3D
	entry.pivot.add_child(copy)
	look.dress(copy, true)
	entry.materials = look.get_toon_materials().duplicate()
	look.dress(model, false)
	look.free()
	for material in entry.materials:
		material.set_shader_parameter(&"light_direction", _light)
	entry.texels = ceili(radius * 2.0 / PIXEL_SIZE) + 2 * MARGIN
	_viewport.add_child(entry.pivot)
	entry.display = MeshInstance3D.new()
	entry.display.name = "Display"
	entry.display.top_level = true
	entry.display.material_override = _material
	entry.display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	entry.display.mesh = ArrayMesh.new()
	_entries[pickup] = entry
	_relayout = true
	return entry.display


func remove(pickup: Node3D) -> void:
	var entry: Entry = _entries.get(pickup)
	if entry == null:
		return
	_entries.erase(pickup)
	# At once, or its cell would keep drawing it next to the next item there.
	entry.pivot.free()
	_relayout = true


func get_capture_viewport() -> SubViewport:
	return _viewport


func get_item_count() -> int:
	return _entries.size()


## How often the capture was redrawn (tests).
func get_redraw_count() -> int:
	return _redraws


## Moves every quad and redraws the capture if anything in it changed.
func update() -> void:
	if not is_inside_tree() or _entries.is_empty():
		return
	var turned := _sync_view()
	var redraw := _sync_light(turned) or turned
	if _relayout:
		_layout()
		redraw = true
	for pickup: Node3D in _entries:
		var entry: Entry = _entries[pickup]
		var now := pickup.global_transform
		if not (redraw or entry.dirty or now != entry.seen):
			continue
		if entry.dirty or turned:
			_build_quad(entry)
		entry.dirty = false
		entry.seen = now
		var snap := PixelModel.pixel_snap_offset(now.origin, _basis, PIXEL_SIZE)
		var inverse := _basis.inverse()
		entry.pivot.transform = Transform3D(inverse * now.basis, _cell_center(entry.cell) - inverse * snap)
		entry.display.global_transform = Transform3D(_basis, now.origin + snap)
		redraw = true
	if redraw:
		_redraws += 1
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Whether the game camera's angle changed.
func _sync_view() -> bool:
	var camera := get_viewport().get_camera_3d()
	var basis := camera.global_basis.orthonormalized() if camera != null else Basis(Vector3.RIGHT, -FALLBACK_PITCH)
	if basis.is_equal_approx(_basis):
		return false
	_basis = basis
	return true


## The scene's sun as the capture camera sees it. Whether it changed.
func _sync_light(turned: bool) -> bool:
	if not is_instance_valid(_sun) or not _sun.is_inside_tree():
		# Searching the scene is slow: only when something joined or turned.
		if not (_relayout or turned):
			return false
		_sun = _find_sun()
	var direction := _fallback_light
	if _sun != null:
		direction = -_sun.global_basis.z
	var light := _basis.inverse() * direction.normalized()
	if light.is_equal_approx(_light):
		return false
	_light = light
	for entry: Entry in _entries.values():
		for material in entry.materials:
			material.set_shader_parameter(&"light_direction", light)
	return true


func _find_sun() -> DirectionalLight3D:
	for light in get_viewport().find_children("*", "DirectionalLight3D", true, false):
		if (light as Node3D).visible and (light as Node3D).get_world_3d() == get_viewport().find_world_3d():
			return light
	return null


## Gives every item a cell, growing the capture when needed.
func _layout() -> void:
	_relayout = false
	var need := CELL_STEP
	for entry: Entry in _entries.values():
		need = maxi(need, entry.texels)
	var cell := maxi(cell_size, ceili(float(need) / CELL_STEP) * CELL_STEP)
	var across := columns
	while across * across < _entries.size():
		across *= 2
	var resized := cell != cell_size or across != columns or _viewport.size.x != cell * across
	if resized:
		cell_size = cell
		columns = across
		_viewport.size = Vector2i.ONE * cell * across
		_camera.size = cell * across * PIXEL_SIZE
	var taken := {}
	for entry: Entry in _entries.values():
		if entry.cell >= 0:
			taken[entry.cell] = true
	var next := 0
	for entry: Entry in _entries.values():
		if entry.cell < 0:
			while taken.has(next):
				next += 1
			taken[next] = true
			entry.cell = next
			entry.dirty = true
		entry.dirty = entry.dirty or resized


## Middle of a cell in the capture's world (cells count from the top left).
func _cell_center(cell: int) -> Vector3:
	var half := columns * 0.5
	return Vector3(cell % columns + 0.5 - half, half - 0.5 - floorf(cell / float(columns)), 0.0) * cell_size * PIXEL_SIZE


## The quad showing [param entry]'s part of its cell, facing the camera. Its
## lower half is slid towards the camera until it lies flat at the item's
## middle: the picture is the same, but the ground doesn't cover it.
func _build_quad(entry: Entry) -> void:
	# Even, so the middle of the quad is a texel edge like the cell's.
	var texels := mini(entry.texels + entry.texels % 2, cell_size)
	var half := texels * 0.5 * PIXEL_SIZE
	var slide := half * clampf(_basis.y.y / maxf(_basis.z.y, 0.01), 0.0, 4.0)
	var uv_center := Vector2(entry.cell % columns + 0.5, floorf(entry.cell / float(columns)) + 0.5) / columns
	var uv_half := texels * 0.5 / float(cell_size * columns)
	var points := PackedVector3Array()
	var uvs := PackedVector2Array()
	for row: float in [1.0, 0.0, -1.0]:
		for side: float in [-1.0, 1.0]:
			points.append(Vector3(side * half, row * half, slide if row < 0.0 else 0.0))
			uvs.append(uv_center + Vector2(side, -row) * uv_half)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 2, 1, 3, 2, 3, 4, 4, 3, 5])
	var mesh := entry.display.mesh as ArrayMesh
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


class Entry:
	var pivot: Node3D
	var display: MeshInstance3D
	var materials: Array[ShaderMaterial] = []
	## Texels per side the item needs at any turn.
	var texels: int
	var cell: int = -1
	var seen: Transform3D
	var dirty: bool = true
