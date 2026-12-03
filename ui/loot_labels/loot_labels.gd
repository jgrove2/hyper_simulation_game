class_name LootLabels
extends CanvasLayer
## Names the loot on the ground while the PickupComponent is in reveal mode
## (show pickups held): one small LootTag per ItemPickup within
## [member nearby_distance] of the player, pooled, drawn in screen space so it
## stays crisp next to the pixelated characters. At any other time nothing is
## shown. The focused item has the PickupPrompt's tag instead. Tags never
## overlap: a tag that would cover another moves up, with a thin line down to
## its item.
##
## It also tells the PickupComponent which item the mouse is over (the item
## itself or its tag). Clicks are left alone: left click stays attack.

@export var pickups: PickupComponent
@export var prompt: PickupPrompt
## Ground distance to the player within which items are named, metres.
@export var nearby_distance: float = 6.0
## Tag height above the item, metres.
@export var anchor_height: float = 0.25
## Gap kept between tags, pixels.
@export var spacing: float = 2.0
## How close to an item (pixels) the mouse counts as over it.
@export var hover_radius: float = 26.0

## Set to a Vector2 to force the mouse position (tests). Null = normal.
var mouse_override: Variant = null

var _root: Control
## ItemPickup instance id -> LootTag.
var _tags: Dictionary[int, LootTag] = {}
var _pool: Array[LootTag] = []
## Leader lines drawn this frame: [tag bottom, item, colour].
var _leaders: Array[Array] = []


## Moves rects up until none overlap each other or [param fixed]. Lowest on
## screen first, so the nearest items' tags stay put. Returns the new rects
## in the same order.
static func resolve_overlaps(
	rects: Array[Rect2], fixed: Array[Rect2] = [], gap: float = 0.0
) -> Array[Rect2]:
	var order := range(rects.size())
	order.sort_custom(
		func(a: int, b: int) -> bool:
			return (
				rects[a].position.y > rects[b].position.y
				if rects[a].position.y != rects[b].position.y
				else a < b
			)
	)
	var placed: Array[Rect2] = fixed.duplicate()
	var result: Array[Rect2] = rects.duplicate()
	for index: int in order:
		var rect := rects[index]
		var moved := true
		while moved:
			moved = false
			for other in placed:
				if rect.grow(gap * 0.5).intersects(other.grow(gap * 0.5)):
					rect.position.y = other.position.y - rect.size.y - gap
					moved = true
		placed.append(rect)
		result[index] = rect
	return result


## Screen point [param height] metres over [param pickup], or
## LootTag.OFF_SCREEN when there is no camera or it is behind it.
static func item_anchor(camera: Camera3D, pickup: ItemPickup, height: float) -> Vector2:
	if camera == null or not is_instance_valid(pickup) or not pickup.is_inside_tree():
		return LootTag.OFF_SCREEN
	var point := pickup.global_position + Vector3.UP * height
	if camera.is_position_behind(point):
		return LootTag.OFF_SCREEN
	return camera.unproject_position(point)


func _ready() -> void:
	_root = Control.new()
	_root.name = "Root"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.draw.connect(_draw_leaders)
	add_child(_root)
	if pickups != null:
		pickups.revealing_changed.connect(func(_on: bool) -> void: update())


func _process(_delta: float) -> void:
	update()


## One step: which items have tags and where they sit.
func update() -> void:
	if pickups == null or pickups.body == null:
		return
	var seen: Dictionary[int, bool] = {}
	for node in get_tree().get_nodes_in_group(&"item_pickup"):
		var pickup := node as ItemPickup
		if pickup == null or pickup.item == null or pickup.is_queued_for_deletion():
			continue
		var key := pickup.get_instance_id()
		seen[key] = true
		if not wants_tag(pickup):
			if _tags.has(key):
				_free_tag(key)
			continue
		if not _tags.has(key):
			_tags[key] = _take_tag()
		(_tags[key] as LootTag).show_pickup(pickup)
	for key in _tags.keys():
		if not seen.has(key):
			_free_tag(key)
	layout()
	_update_hover()


## Whether [param pickup] should be named now (the focused one never is: it
## has the prompt).
func wants_tag(pickup: ItemPickup) -> bool:
	if not pickups.revealing or _has_prompt(pickup):
		return false
	var distance := ReachScore.ground_distance(pickups.body.global_position, pickup.global_position)
	return distance <= nearby_distance


## The tag naming [param pickup], or null.
func get_tag(pickup: ItemPickup) -> LootTag:
	return _tags.get(pickup.get_instance_id())


## Whether [param pickup]'s tag can be seen.
func is_tag_shown(pickup: ItemPickup) -> bool:
	var tag := get_tag(pickup)
	return tag != null and tag.visible


## Puts every tag over its item, then moves colliding ones up.
func layout() -> void:
	_leaders.clear()
	_root.queue_redraw()
	var camera := get_viewport().get_camera_3d()
	var screen := get_viewport().get_visible_rect()
	var tags: Array[LootTag] = []
	var rects: Array[Rect2] = []
	for tag: LootTag in _tags.values():
		tag.visible = false
		var anchor := item_anchor(camera, tag.pickup, anchor_height)
		if anchor == LootTag.OFF_SCREEN or not screen.grow(20.0).has_point(anchor):
			continue
		tag.visible = true
		tag.size = tag.get_combined_minimum_size()
		tags.append(tag)
		rects.append(Rect2((anchor - Vector2(tag.size.x * 0.5, tag.size.y)).round(), tag.size))
	var fixed: Array[Rect2] = []
	if prompt != null and prompt.is_shown():
		fixed.append(prompt.get_tag_rect())
	var placed := resolve_overlaps(rects, fixed, spacing)
	for i in tags.size():
		tags[i].position = placed[i].position
		if rects[i].position.y - placed[i].position.y > 4.0:
			var color := LootTag.category_color(tags[i].pickup.item)
			color.a = 0.6
			_leaders.append(
				[
					Vector2(placed[i].get_center().x, placed[i].end.y),
					Vector2(rects[i].get_center().x, rects[i].end.y + 4.0),
					color
				]
			)


## The item under [param mouse]: its tag, else the nearest item on screen.
func find_hovered(mouse: Vector2) -> ItemPickup:
	if prompt != null and prompt.is_shown() and prompt.get_tag_rect().has_point(mouse):
		return pickups.focused if is_instance_valid(pickups.focused) else null
	for tag: LootTag in _tags.values():
		if tag.visible and Rect2(tag.position, tag.size).has_point(mouse):
			return tag.pickup
	var camera := get_viewport().get_camera_3d()
	var best: ItemPickup = null
	var best_distance := hover_radius
	for pickup in pickups.nearby:
		if not is_instance_valid(pickup):
			continue
		var distance := item_anchor(camera, pickup, 0.0).distance_to(mouse)
		if distance <= best_distance:
			best = pickup
			best_distance = distance
	return best


func _update_hover() -> void:
	# The mouse only counts while it is the device being aimed with.
	var player := pickups.controller as PlayerController
	var aiming := player != null and player.aim_device == PlayerController.AimDevice.MOUSE
	if mouse_override == null and not aiming:
		pickups.set_hovered(null)
		return
	var mouse: Vector2 = (
		mouse_override if mouse_override != null else get_viewport().get_mouse_position()
	)
	pickups.set_hovered(find_hovered(mouse))


func _has_prompt(pickup: ItemPickup) -> bool:
	return prompt != null and prompt.is_shown() and pickups.focused == pickup


func _take_tag() -> LootTag:
	var tag: LootTag = _pool.pop_back() if not _pool.is_empty() else null
	if tag == null:
		tag = LootTag.new()
		_root.add_child(tag)
	return tag


func _free_tag(key: int) -> void:
	var tag := _tags[key]
	_tags.erase(key)
	tag.show_pickup(null)
	_pool.append(tag)


func _draw_leaders() -> void:
	for leader: Array in _leaders:
		_root.draw_line(leader[0], leader[1], leader[2], 1.0)
