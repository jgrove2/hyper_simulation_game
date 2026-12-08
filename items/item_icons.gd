class_name ItemIcons
extends RefCounted
## Finds the icon for an item, in this order:
## 1. [member ItemData.icon] when set (hand-made art wins).
## 2. A render of the item's 3D model ([method ItemData.get_world_model]),
##    at full resolution with the model's own materials, lit by a sun and
##    soft ambient light. Rendered once per item id and cached, so the icon is
##    always the real asset. Draw it with linear filtering.
## 3. res://assets/items/icons/<id>.png (placeholder pixel art for items without a
##    model yet, e.g. armour).
## 4. res://assets/items/icons/unknown_item.png.

const ICON_DIR := "res://assets/items/icons/"
const UNKNOWN := "res://assets/items/icons/unknown_item.png"
## Pixels per side of rendered icons: twice a 48 px inventory cell, so they
## stay sharp when the UI is scaled up.
const RENDER_SIZE := 96
## Free room around the model, as a share of the icon.
const PADDING := 0.08

static var _cache: Dictionary[String, Texture2D] = {}
static var _host: Node


static func get_icon(item: ItemData) -> Texture2D:
	if item == null:
		return null
	if item.icon != null:
		return item.icon
	var id := String(item.id) if item.id != &"" else str(item.get_instance_id())
	var scene := item.get_world_model()
	var model_key := scene.resource_path if scene != null else ""
	if scene != null and model_key.is_empty():
		model_key = str(scene.get_instance_id())
	var key := id + "|" + model_key
	if _cache.has(key) and is_instance_valid(_cache[key]):
		return _cache[key]
	var texture: Texture2D = null
	if scene != null:
		texture = _render(key.sha256_text(), scene)
	if texture == null:
		var path := ICON_DIR + id + ".png"
		if ResourceLoader.exists(path):
			texture = load(path) as Texture2D
	if texture == null and ResourceLoader.exists(UNKNOWN):
		texture = load(UNKNOWN) as Texture2D
	_cache[key] = texture
	return texture


## Whether [param texture] is a live render (not a pixel-art file). Renders
## want linear filtering, pixel-art files nearest.
static func is_render(texture: Texture2D) -> bool:
	return texture is ViewportTexture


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
	var viewport := _make_viewport(key)
	var pivot := Node3D.new()
	viewport.add_child(pivot)
	pivot.add_child(model)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = _make_environment()
	viewport.add_child(camera)
	_frame(pivot, model, camera)
	_add_sun(viewport)
	if _host.is_inside_tree():
		_host.add_child(viewport)
	else:
		_host.add_child.call_deferred(viewport)
	return viewport.get_texture()


## A small transparent viewport with a private world for one icon.
static func _make_viewport(viewport_name: String) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.name = viewport_name
	viewport.size = Vector2i(RENDER_SIZE, RENDER_SIZE)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.positional_shadow_atlas_size = 0
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return viewport


static func _make_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.95)
	env.ambient_light_energy = 0.55
	return env


## A sun from the upper left, in front of the model, like the game's.
static func _add_sun(viewport: SubViewport) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45.0), deg_to_rad(-35.0), 0.0)
	sun.light_energy = 1.1
	viewport.add_child(sun)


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
	camera.size = maxf(bounds.size.x, bounds.size.y) / (1.0 - 2.0 * PADDING)
	camera.position = center + Vector3(0.0, 0.0, longest * 3.0 + 1.0)
	camera.look_at_from_position(camera.position, center, Vector3.UP)
	camera.far = longest * 6.0 + 10.0


## Tight AABB of every mesh's vertices under [param node], in the space [param to_parent]
## maps the node into (the node's own transform is applied below it).
static func _bounds(node: Node3D, to_parent: Transform3D) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array[Array] = [[node, to_parent * node.transform]]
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
