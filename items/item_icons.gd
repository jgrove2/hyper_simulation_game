class_name ItemIcons
extends RefCounted
## Finds the icon for an item, in this order:
## 1. [member ItemData.icon] when set (hand-made art wins).
## 2. A render of the item's 3D model: ItemData's "model" scene, or a
##    weapon's or shield's model_scene. Rendered once per item id as pixel art, the way
##    PixelModel draws characters and held weapons: toon-shaded into a low-res
##    capture, then given a 1-texel outline by pixel_display.gdshader. Cached,
##    so the icon is always the real asset. Draw it with nearest filtering.
## 3. res://items/icons/<id>.png (placeholder pixel art for items without a
##    model yet, e.g. armour).
## 4. res://items/icons/unknown_item.png.

const ICON_DIR := "res://items/icons/"
const UNKNOWN := "res://items/icons/unknown_item.png"
## Texels per side of rendered icons. A cell draws them 44 px wide: exactly
## two screen pixels per texel, so every texel is the same size.
const RENDER_SIZE := 22
## How far the game camera looks down (CameraRig.pitch_degrees), radians.
const GAME_PITCH := deg_to_rad(35.0)
const DISPLAY_SHADER := preload("res://components/visuals/pixel_display.gdshader")

static var _cache: Dictionary = {}
static var _host: Node


static func get_icon(item: ItemData) -> Texture2D:
	if item == null:
		return null
	if item.icon != null:
		return item.icon
	var key := String(item.id) if item.id != &"" else str(item.get_instance_id())
	if _cache.has(key) and is_instance_valid(_cache[key]):
		return _cache[key]
	var texture: Texture2D = null
	var scene := get_model_scene(item)
	if scene != null:
		texture = _render(key, scene)
	if texture == null:
		var path := ICON_DIR + key + ".png"
		if ResourceLoader.exists(path):
			texture = load(path) as Texture2D
	if texture == null and ResourceLoader.exists(UNKNOWN):
		texture = load(UNKNOWN) as Texture2D
	_cache[key] = texture
	return texture


## Whether [param texture] is a live render (not a pixel-art file).
static func is_render(texture: Texture2D) -> bool:
	return texture is ViewportTexture


## The item's 3D model: ItemData.model when the item has one, else a
## weapon's or shield's model_scene. Null when there is none.
static func get_model_scene(item: ItemData) -> PackedScene:
	var model: Variant = item.get(&"model")
	if model is PackedScene:
		return model
	if item is WeaponData and (item as WeaponData).model_scene != null:
		return (item as WeaponData).model_scene
	if item is ShieldData and (item as ShieldData).model_scene != null:
		return (item as ShieldData).model_scene
	return null


## Frees the renders (tests, or after models change in the editor).
static func clear_cache() -> void:
	_cache.clear()
	if is_instance_valid(_host):
		_host.queue_free()
	_host = null


static func _render(key: String, scene: PackedScene) -> Texture2D:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	if not is_instance_valid(_host):
		_host = Node.new()
		_host.name = "ItemIconRenderer"
		_host.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child.call_deferred(_host)
	var model := scene.instantiate() as Node3D
	if model == null:
		return null
	var capture := _make_viewport("Capture")
	var pivot := Node3D.new()
	capture.add_child(pivot)
	pivot.add_child(model)
	_dress(model)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = _make_environment()
	capture.add_child(camera)
	_frame(pivot, model, camera)
	var viewport := _make_viewport(key)
	# Nested, because inner viewports are drawn before the one around them.
	viewport.add_child(capture)
	_add_display(viewport, capture.get_texture())
	if _host.is_inside_tree():
		_host.add_child(viewport)
	else:
		_host.add_child.call_deferred(viewport)
	return viewport.get_texture()


## A viewport of one texel per icon pixel, with the settings of PixelModel's.
static func _make_viewport(viewport_name: String) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.name = viewport_name
	viewport.size = Vector2i(RENDER_SIZE, RENDER_SIZE)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.positional_shadow_atlas_size = 0
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return viewport


static func _make_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	return env


## Toon-shades [param model] with PixelModel's own code and default look. The
## PixelModel never enters the tree, so it builds no capture of its own.
static func _dress(model: Node3D) -> void:
	var look := PixelModel.new()
	look.dress(model, true)
	# The icon camera looks straight ahead, the game's looks down: turn the sun
	# with it, so a face shown to the player is lit like in the world.
	var light := look.fallback_light_direction.normalized().rotated(Vector3.RIGHT, GAME_PITCH)
	for material in look.get_toon_materials():
		material.set_shader_parameter(&"light_direction", light)
	look.free()


## Fills [param viewport] with [param image], one texel to one texel, through
## the shader that outlines PixelModel's captures.
static func _add_display(viewport: SubViewport, image: Texture2D) -> void:
	var look := PixelModel.new()
	var material := ShaderMaterial.new()
	material.shader = DISPLAY_SHADER
	material.set_shader_parameter(&"outline", look.outline_enabled)
	material.set_shader_parameter(&"outline_color", look.outline_color)
	material.set_shader_parameter(&"image", image)
	look.free()
	var quad := MeshInstance3D.new()
	quad.mesh = QuadMesh.new()
	quad.material_override = material
	viewport.add_child(quad)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.0
	camera.position = Vector3(0.0, 0.0, 1.0)
	camera.environment = _make_environment()
	viewport.add_child(camera)


## Points [param camera] at the model from a three-quarter view. Long thin
## models (blades, spears) are laid on the diagonal like classic item icons.
static func _frame(pivot: Node3D, model: Node3D, camera: Camera3D) -> void:
	var bounds := _bounds(model, Transform3D.IDENTITY)
	var size := bounds.size
	var longest := maxf(size.x, maxf(size.y, size.z))
	if longest <= 0.0:
		longest = 1.0
	var is_blade := size.y >= longest * 0.99 and size.y > 2.0 * maxf(size.x, size.z)
	if is_blade:
		# Blade along +Y: tip to the top right, flat towards the camera.
		pivot.rotation = Vector3(0.0, 0.0, -PI / 4.0)
	else:
		pivot.rotation = Vector3(deg_to_rad(20.0), deg_to_rad(-35.0), 0.0)
	bounds = _bounds(model, pivot.transform)
	var center := bounds.get_center()
	# A free texel on every side for the outline.
	camera.size = maxf(bounds.size.x, bounds.size.y) * RENDER_SIZE / (RENDER_SIZE - 2.0)
	if is_blade:
		# Off the diagonal row of texel centres, so crossguards a texel thin
		# stay joined to the blade.
		center += Vector3(0.25, 0.25, 0.0) * camera.size / RENDER_SIZE
	camera.position = center + Vector3(0.0, 0.0, longest * 3.0 + 1.0)
	camera.look_at_from_position(camera.position, center, Vector3.UP)
	camera.far = longest * 6.0 + 10.0


## Tight AABB of every mesh's vertices under [param node], in the space [param to_parent]
## maps the node into (the node's own transform is applied below it).
static func _bounds(node: Node3D, to_parent: Transform3D) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array = [[node, to_parent * node.transform]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var current: Node3D = entry[0]
		var xform: Transform3D = entry[1]
		if current is MeshInstance3D and (current as MeshInstance3D).mesh != null:
			# Vertices, not the mesh's box: a rotated box is bigger than the model.
			for point in (current as MeshInstance3D).mesh.get_faces():
				if first:
					result = AABB(xform * point, Vector3.ZERO)
					first = false
				else:
					result = result.expand(xform * point)
		for child in current.get_children():
			if child is Node3D:
				stack.append([child, xform * (child as Node3D).transform])
	return result
