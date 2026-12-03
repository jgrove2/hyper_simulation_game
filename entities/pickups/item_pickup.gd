class_name ItemPickup
extends RigidBody3D
## An item lying in the world, as a physics object: it falls, tumbles and
## settles on the ground (items placed in a level and items dropped from the
## inventory alike). Once it has settled its physics freeze, so walking
## through loot doesn't scatter it. It does nothing on its own: a
## PickupComponent (the player's) finds the ones in reach and calls
## [method give_to]; PickupPrompt and LootLabels draw the tags.
##
## Collision: layer 4 ("items"); it collides with the world (layer 1, which
## includes creature bodies) and with other items. Creatures don't collide
## back, so items never block movement.
##
## Look: [member ItemData.model] (weapons: [member WeaponData.model_scene]),
## drawn as pixel art by the viewport's shared ItemCapture; the mesh in the
## world only casts the shadow.
## Items without one get a placeholder of boxes. The collision box is fitted
## to the look. [method set_highlighted] outlines it.
##
## Items on the ground are never stacked: every pickup holds exactly one item.
## One that is placed or tossed with [member count] above 1 splits itself into
## that many at the end of the frame. Nor do they pile up: [method scatter]
## tosses a batch in a ring, every [method toss] steers away from spots another
## item lies in or is flying to, and an item that still comes to rest against
## another hops clear of it.

signal picked_up(by: Node, item: ItemData, count: int)
## Came to rest (again, after a toss).
signal landed
signal highlight_changed(on: bool)

## Physics layer bit for items (layer 4).
const ITEMS_LAYER := 1 << 3
## Layers an item collides with: the world (1) and other items (4).
const ITEMS_MASK := 1 | ITEMS_LAYER
## Smallest side of a placeholder's collision box, metres.
const MIN_THICKNESS := 0.08
## Smallest side of a model's collision box, metres. Thin, so a slice of
## bread or a blade lies on the ground rather than hovering over it.
const MIN_MODEL_THICKNESS := 0.05
## Smallest ground distance between landing spots, metres.
const SCATTER_SPACING := 0.5
## Tosses aim this much further apart, since items bounce and roll a little.
const SCATTER_MARGIN := 0.25
## Slower than this (m/s and rad/s) for SETTLE_TIME counts as settled.
const SETTLE_SPEED := 0.08
const SETTLE_SPIN := 0.4
const SETTLE_TIME := 0.25
## An item still jittering after this long settles if it is not moving off.
const SETTLE_TIMEOUT := 4.0
## Standing taller than this many times its base is balanced on an end.
const BALANCE_RATIO := 2.5
## After this long in motion it is slowed down hard (a toss lands well before).
const CALM_AFTER := 1.3
const CALM_DAMP := 10.0
## Fastest spin of a toss, rad/s: faster drives thin items into the ground.
const MAX_SPIN := 4.0
## Seconds it takes to fall over.
const TIP_TIME := 0.25
## Settling nearer than this to another item makes it hop away, metres.
const CROWDED_DISTANCE := SCATTER_SPACING
const MAX_NUDGES := 6
## Upward speed of that hop, m/s.
const NUDGE_LIFT := 1.8
## Upward speed of a [method scatter] toss, m/s.
const SCATTER_LIFT := 2.5

@export var item: ItemData
## Spawn this many: above 1, the pickup splits into singles (see above).
@export_range(1, 999) var count: int = 1

## Set by [method toss] and when a bag refuses the item: no pickup on touch
## until the player has stepped away (else dropped bread would jump back).
var auto_pickup_blocked: bool = false
var highlighted: bool = false

var _model: Node3D
var _shape: CollisionShape3D
var _outline: ItemOutline
var _display: MeshInstance3D
var _capture: ItemCapture
var _settled: bool = false
var _still_time: float = 0.0
var _moving_time: float = 0.0
## Falling over, 0..1, or -1 when not.
var _tip_progress: float = -1.0
var _tip_from: Transform3D
var _tip_axis: Vector3
var _tip_pivot: Vector3
## Where the current toss should come down, while in flight. Null otherwise.
var _landing_spot: Variant = null
var _toss_velocity: Vector3
var _nudges: int = 0
var _split_queued: bool = false


func _ready() -> void:
	add_to_group(&"item_pickup")
	# Flattens the grass it lies in, so small items aren't buried.
	add_to_group(&"grass_trampler")
	collision_layer = ITEMS_LAYER
	collision_mask = ITEMS_MASK
	continuous_cd = true
	if physics_material_override == null:
		var material := PhysicsMaterial.new()
		material.friction = 0.9
		material.bounce = 0.1
		physics_material_override = material
	_build_look()
	_queue_split()


func _enter_tree() -> void:
	# Also when moved to another place in the tree.
	if _model != null:
		_show_in_capture()


func _exit_tree() -> void:
	if is_instance_valid(_capture):
		_capture.remove(self)
	_capture = null


func _physics_process(delta: float) -> void:
	update_settling(delta)


## One step towards rest: freezes the body once it has been still a while.
func update_settling(delta: float) -> void:
	if _tip_progress >= 0.0:
		_tip(delta)
		return
	if freeze:
		return
	_moving_time += delta
	var speed := linear_velocity.length()
	if sleeping or (speed < SETTLE_SPEED and angular_velocity.length() < SETTLE_SPIN):
		_still_time += delta
	else:
		_still_time = 0.0
	# Thin boxes can rattle on the ground and flasks roll: calm them down.
	if _moving_time > CALM_AFTER:
		linear_damp = CALM_DAMP
		angular_damp = CALM_DAMP
	if _still_time >= SETTLE_TIME or (_moving_time >= SETTLE_TIMEOUT and speed < SETTLE_SPEED * 4.0):
		_come_to_rest()


## Whether it stands on an end or edge (a sword on its pommel, a slice of
## bread on its crust) instead of lying down.
func is_balanced_on_end() -> bool:
	var box := get_box_size()
	var sides := [box.x, box.y, box.z]
	var up := _upright_axis()
	if absf((global_basis[up] as Vector3).normalized().y) < 0.9:
		return false
	var thinnest := INF
	for axis in 3:
		if axis != up:
			thinnest = minf(thinnest, sides[axis])
	return sides[up] > thinnest * BALANCE_RATIO


## Whether another item already lies within CROWDED_DISTANCE.
func is_crowded() -> bool:
	for node in get_tree().get_nodes_in_group(&"item_pickup"):
		var other := node as ItemPickup
		if other == null or other == self or not other.freeze or other.is_queued_for_deletion():
			continue
		var gap := other.global_position - global_position
		if absf(gap.y) < 1.0 and Vector2(gap.x, gap.z).length() < CROWDED_DISTANCE:
			return true
	return false


func is_settled() -> bool:
	return _settled


func get_display_name() -> String:
	return item.display_name if item != null else "?"


## Throws the item, e.g. when dropped from the inventory. The direction is
## turned (or the throw lengthened) when another item is in the way of the
## landing spot.
func toss(velocity: Vector3, spin: Vector3 = Vector3.ZERO) -> void:
	_nudges = 0
	auto_pickup_blocked = true
	_toss_velocity = velocity
	_launch(velocity, spin)
	_queue_split()


## The throw itself: wakes the item and steers it to a clear landing spot.
func _launch(velocity: Vector3, spin: Vector3 = Vector3.ZERO) -> void:
	wake()
	# In flight it passes through other items; its landing spot is clear.
	collision_mask = 1
	linear_velocity = _steer_clear(velocity)
	angular_velocity = spin.limit_length(MAX_SPIN)


## Unfreezes a settled item so it falls again.
func wake() -> void:
	freeze = false
	sleeping = false
	linear_damp = 0.0
	angular_damp = 2.0
	_settled = false
	_still_time = 0.0
	_moving_time = 0.0
	_tip_progress = -1.0
	_landing_spot = null


## Tosses [param pickups] (already in the tree) from [param center] so they
## land in a ring, at least SCATTER_SPACING apart.
static func scatter(pickups: Array[ItemPickup], center: Vector3) -> void:
	var offsets := ring_offsets(pickups.size(), SCATTER_SPACING + SCATTER_MARGIN)
	for i in pickups.size():
		pickups[i].global_position = center
		var time := pickups[i]._flight_time(SCATTER_LIFT)
		pickups[i].toss(offsets[i] / time + Vector3.UP * SCATTER_LIFT)


## [param amount] ground offsets on a ring, at least [param spacing] apart
## and at least that far from the middle.
static func ring_offsets(amount: int, spacing: float = SCATTER_SPACING) -> Array[Vector3]:
	var offsets: Array[Vector3] = []
	var radius := spacing
	if amount > 1:
		radius = maxf(spacing, spacing / (2.0 * sin(PI / amount)))
	for i in amount:
		offsets.append(Vector3(0, 0, radius).rotated(Vector3.UP, TAU * i / amount))
	return offsets


## Puts exactly one item in [param inventory]; nothing is ever equipped.
## Returns false, leaving it on the ground, if the bag refused it.
func give_to(inventory: InventoryComponent) -> bool:
	if item == null or inventory == null or is_queued_for_deletion():
		return false
	if inventory.add_item(item, 1) <= 0:
		return false
	count -= 1
	picked_up.emit(inventory.user, item, 1)
	if count > 0:
		return true
	remove_from_group(&"item_pickup")
	set_highlighted(false)
	_wake_neighbours()
	queue_free()
	return true


## Draws an outline around the item (the focused one).
func set_highlighted(on: bool) -> void:
	if highlighted == on:
		return
	highlighted = on
	if on and _outline == null:
		_outline = ItemOutline.new()
		_outline.build(_display)
	if _outline != null:
		_outline.visible = on
	highlight_changed.emit(on)


## The model scene the item shows, or null for the placeholder.
static func get_model_scene(of: ItemData) -> PackedScene:
	if of == null:
		return null
	if of.model == null and of is WeaponData:
		return (of as WeaponData).model_scene
	return of.model


## The quad in the world that shows the item's pixel picture.
func get_display() -> MeshInstance3D:
	return _display


## The ring around the item, or null until it was first highlighted.
func get_outline() -> ItemOutline:
	return _outline


## The node holding the model or placeholder, centred on the body.
func get_model() -> Node3D:
	return _model


## Size of the collision box (fitted to the look).
func get_box_size() -> Vector3:
	if _shape != null and _shape.shape is BoxShape3D:
		return (_shape.shape as BoxShape3D).size
	return Vector3.ZERO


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


## The local axis that points most nearly straight up (or down).
func _upright_axis() -> int:
	var best := 0
	for axis in 3:
		if absf((global_basis[axis] as Vector3).y) > absf((global_basis[best] as Vector3).y):
			best = axis
	return best


## Starts laying a balanced item down, over the wider side of its base.
func _start_tipping() -> void:
	var box := get_box_size()
	var up := _upright_axis()
	var a := (up + 1) % 3
	var b := (up + 2) % 3
	var thin := a if box[a] < box[b] else b
	var side: Vector3 = global_basis[thin]
	side = Vector3(side.x, 0.0, side.z).normalized()
	_tip_from = global_transform
	_tip_axis = Vector3.UP.cross(side).normalized()
	_tip_pivot = global_position + Vector3.DOWN * box[up] * 0.5 + side * box[thin] * 0.5
	_tip_progress = 0.0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = true


## Turns it about its foot by code: a thin box falling over by physics can
## dig its far end into the ground.
func _tip(delta: float) -> void:
	_tip_progress = minf(_tip_progress + delta / TIP_TIME, 1.0)
	var turn := Basis(_tip_axis, PI * 0.5 * _tip_progress * _tip_progress)
	global_transform = Transform3D(turn * _tip_from.basis, _tip_pivot + turn * (_tip_from.origin - _tip_pivot))
	if _tip_progress >= 1.0:
		_come_to_rest()


## Splits a pickup with several items at the end of the frame, once whoever
## made it has placed it and tossed it.
func _queue_split() -> void:
	if count > 1 and not _split_queued:
		_split_queued = true
		_split.call_deferred()


## Turns the extra items into pickups of their own, next to this one. They
## fly along when it was tossed; a placed one stays and the rest hop aside.
func _split() -> void:
	_split_queued = false
	if not is_inside_tree() or is_queued_for_deletion():
		return
	var extra := count - 1
	count = mini(count, 1)
	for i in extra:
		var other: ItemPickup = load(scene_file_path).instantiate() if scene_file_path != "" else ItemPickup.new()
		other.item = item
		get_parent().add_child(other)
		other.global_transform = global_transform
		for body in get_collision_exceptions():
			other.add_collision_exception_with(body)
		other.auto_pickup_blocked = auto_pickup_blocked
		var velocity := _toss_velocity if auto_pickup_blocked else Vector3.UP * SCATTER_LIFT
		other._launch(velocity + Vector3.UP * randf_range(0.0, 0.8), Vector3.UP * randf_range(-4.0, 4.0))


## It stopped moving: hop off another item, lie down, or stay.
func _come_to_rest() -> void:
	if _nudges < MAX_NUDGES and is_crowded():
		_nudges += 1
		_launch(Vector3.UP * NUDGE_LIFT)
	elif _tip_progress < 0.0 and is_balanced_on_end():
		_start_tipping()
	else:
		_settle()


## Lowest point of the collision box, below the centre (metres).
func get_drop_to_lowest() -> float:
	var half := get_box_size() * 0.5
	return absf(global_basis.x.y) * half.x + absf(global_basis.y.y) * half.y + absf(global_basis.z.y) * half.z


## Rests it on the ground exactly: a thin box may have dug in a little.
func _snap_to_ground() -> void:
	if not is_inside_tree():
		return
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.3, global_position + Vector3.DOWN * 1.0, 1)
	query.exclude = [get_rid()]
	for body in get_collision_exceptions():
		query.exclude = query.exclude + [(body as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var rest: float = (hit.position as Vector3).y + get_drop_to_lowest()
	if absf(rest - global_position.y) < 0.15:
		global_position.y = rest


func _settle() -> void:
	_snap_to_ground()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = true
	_settled = true
	_landing_spot = null
	collision_mask = ITEMS_MASK
	_tip_progress = -1.0
	landed.emit()


## Items resting on this one would hang in the air: let them drop.
func _wake_neighbours() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(&"item_pickup"):
		var other := node as ItemPickup
		if other == null or other == self or not other.is_settled():
			continue
		var gap := other.global_position - global_position
		if gap.y > 0.02 and Vector2(gap.x, gap.z).length() < 0.6:
			other.wake()


## Seconds until something thrown up at [param lift] reaches the ground.
func _flight_time(lift: float) -> float:
	var height := 0.7
	if is_inside_tree():
		var query := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.DOWN * 5.0, 1)
		for body in get_collision_exceptions():
			query.exclude = query.exclude + [(body as CollisionObject3D).get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			height = global_position.y - (hit.position as Vector3).y
	var gravity := maxf(float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)), 0.1)
	return maxf((lift + sqrt(maxf(lift * lift + 2.0 * gravity * height, 0.0))) / gravity, 0.1)


## [param velocity], changed so the item lands clear of the others.
func _steer_clear(velocity: Vector3) -> Vector3:
	if not is_inside_tree():
		return velocity
	var time := _flight_time(velocity.y)
	var wanted := Vector3(velocity.x, 0.0, velocity.z) * time
	var taken: Array[Vector2] = []
	for node in get_tree().get_nodes_in_group(&"item_pickup"):
		var other := node as ItemPickup
		if other == null or other == self or other.is_queued_for_deletion():
			continue
		var spot: Vector3 = other._landing_spot if other._landing_spot != null else other.global_position
		# Not tossed yet but at the same place (about to be scattered): no spot.
		if other._landing_spot == null and not other.freeze and spot.distance_to(global_position) < 0.01:
			continue
		taken.append(Vector2(spot.x, spot.z))
	var best := find_clear_spot(global_position, wanted, taken, SCATTER_SPACING + SCATTER_MARGIN - 0.01)
	_landing_spot = global_position + best
	var flat := velocity if best == wanted else best / time
	return Vector3(flat.x, velocity.y, flat.z)


## The ground offset from [param from] nearest to [param wanted] that is
## [param spacing] away from every spot in [param taken].
static func find_clear_spot(from: Vector3, wanted: Vector3, taken: Array[Vector2], spacing: float) -> Vector3:
	var candidates: Array[Vector3] = [wanted]
	for ring in range(1, 5 + ceili(sqrt(taken.size()))):
		for i in 12 * ring:
			candidates.append(wanted + Vector3(0, 0, ring * spacing * 0.75).rotated(Vector3.UP, TAU * i / (12.0 * ring)))
	for offset in candidates:
		var spot := Vector2(from.x + offset.x, from.z + offset.z)
		var clear := true
		for other in taken:
			if spot.distance_to(other) < spacing:
				clear = false
				break
		if clear:
			return offset
	return wanted


func _build_look() -> void:
	_model = Node3D.new()
	_model.name = "Model"
	add_child(_model)
	var scene := get_model_scene(item)
	var min_thickness := MIN_THICKNESS
	if scene != null and scene.can_instantiate():
		_model.add_child(scene.instantiate())
		min_thickness = MIN_MODEL_THICKNESS
	else:
		_build_placeholder()
	var bounds := mesh_bounds(_model)
	# Centre the look on the body so it tumbles around its middle.
	_model.position = -bounds.get_center()
	var shape := BoxShape3D.new()
	# Not too thin, so flat items (blades) rest steadily.
	shape.size = bounds.size.max(Vector3.ONE * min_thickness)
	_shape = CollisionShape3D.new()
	_shape.name = "Shape"
	_shape.shape = shape
	add_child(_shape)
	_show_in_capture()


## Hands the look to the viewport's ItemCapture and takes the quad it shows.
func _show_in_capture() -> void:
	if _display != null:
		_display.free()
		_outline = null
	_capture = ItemCapture.of(get_viewport())
	_display = _capture.add(self, _model, mesh_bounds(_model).size.length() * 0.5)
	add_child(_display, false, Node.INTERNAL_MODE_BACK)
	if highlighted:
		highlighted = false
		set_highlighted(true)


func _build_placeholder() -> void:
	var material := StandardMaterial3D.new()
	var parts: Array
	if item is WeaponData:
		material.albedo_color = Color(0.75, 0.77, 0.8)
		material.metallic = 0.6
		material.roughness = 0.35
		parts = [[Vector3(0.06, 0.7, 0.02), Vector3(0, 0.1, 0)], [Vector3(0.3, 0.05, 0.05), Vector3(0, -0.25, 0)], [Vector3(0.05, 0.18, 0.05), Vector3(0, -0.36, 0)]]
	elif item is ConsumableData:
		material.albedo_color = Color(0.8, 0.2, 0.25)
		parts = [[Vector3(0.18, 0.22, 0.18), Vector3(0, -0.2, 0)], [Vector3(0.07, 0.1, 0.07), Vector3(0, -0.04, 0)]]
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
		_model.add_child(mesh)
