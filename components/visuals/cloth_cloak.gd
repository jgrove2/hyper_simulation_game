class_name ClothCloak
extends MeshInstance3D
## A cape simulated as cloth at runtime, cut from a ClothCloakData and hung
## on a humanoid Skeleton3D.
##
## The setup follows Kmitt's "How to make a Cloak/Cape in Godot 3.3": a
## subdivided sheet whose top edge is pinned to bones, and colliders riding on
## bones so the cloth can't sink into the body. The sheet is built in code
## from the skeleton's rest pose, so one ClothCloakData fits every body:
## - the top row is pinned to UpperChest (the middle of the back) and
##   Left/RightShoulder (the ends over the shoulders), so the cape turns,
##   leans and shrugs with the torso; with a hood its top two rows are
##   pinned under the hood's leather mantle, on UpperChest, out of sight;
## - capsules round the spine, hips, legs and arms push the cloth out of the
##   body, so a swinging arm or a stride moves the cape instead of passing
##   through it; the hem also stays above the wearer's feet.
##
## The video's SoftBody3D flaps like a flag in Godot 4.6's physics, whatever
## its damping, so the sheet is stepped here instead: Verlet points held
## together by distance constraints (structure, shear and a softer bend),
## solved [member ClothCloakData.iterations] times per physics step. Only a
## share of the wearer's own travel reaches the cloth
## ([member ClothCloakData.world_inertia]), the rest carries it along, so a
## jog sways the cape without streaming it out behind.
##
## The node is top level and draws the points where they are in the world.
## A jump of the upper back further than [constant TELEPORT_DISTANCE] in one
## step (a respawn, a teleport) hangs the cape afresh.

## A jump of the upper back further than this in one physics step hangs the
## cape afresh instead of letting it stretch after the body.
const TELEPORT_DISTANCE := 1.0
## void_male's hip height: collider radii in ClothCloakData are for it.
const REFERENCE_HIP_HEIGHT := 0.81
## The bone the cape hangs from.
const ANCHOR_BONE := &"UpperChest"
## Colliders: [bone, tip bone or "" for a sphere, ClothCloakData radius,
## arm]. The first is the torso, the body's axis for the arms. An arm keeps
## the cloth on its outside (away from the torso), so an arm swinging inside
## a closed cloak carries the cloth along instead of passing through it; the
## forearm reaches past the wrist over the hand.
const COLLIDERS: Array = [
	[&"Spine", &"Neck", &"torso_radius", false],
	[&"Hips", &"", &"hips_radius", false],
	[&"LeftUpperLeg", &"LeftLowerLeg", &"upper_leg_radius", false],
	[&"RightUpperLeg", &"RightLowerLeg", &"upper_leg_radius", false],
	[&"LeftLowerLeg", &"LeftFoot", &"lower_leg_radius", false],
	[&"RightLowerLeg", &"RightFoot", &"lower_leg_radius", false],
	[&"LeftUpperArm", &"LeftLowerArm", &"upper_arm_radius", true],
	[&"RightUpperArm", &"RightLowerArm", &"upper_arm_radius", true],
	[&"LeftLowerArm", &"LeftHand", &"lower_arm_radius", true],
	[&"RightLowerArm", &"RightHand", &"lower_arm_radius", true],
]
## How far a forearm collider runs on past the wrist, as a share of the
## forearm, so it covers the hand.
const HAND_REACH := 0.45
## How far behind an arm (towards the torso) cloth is still pulled out over
## it, in metres; cloth further in belongs to the far side of the body.
const ARM_SHADOW := 0.3
## An arm further forward than this (the cosine between the body's front
## and the way out to the arm) is out through the open front: the cloth
## only collides with it.
const FORWARD_LIMIT := 0.45
## How far past the cut's own wrap round the body the cape may swing before
## it is turned back (radians).
const FRONT_SLACK := deg_to_rad(40.0)

var data: ClothCloakData
var rig: Skeleton3D
## Step the cloth even when no camera sees it (tests, headless runs).
var simulate_off_screen: bool = false

var _columns: int = 0
var _rows: int = 0
## The first this many points are pinned (whole top rows).
var _pinned: int = 0
## The cut thrown back into a cape (see [method set_parted]): its rest
## points, link lengths and pin offsets, and how far it is parted now and
## where it is heading (0 = closed, 1 = parted).
var _rest_parted: PackedVector3Array = []
var _link_length_closed: PackedFloat32Array = []
var _link_length_parted: PackedFloat32Array = []
var _pin_offsets_parted: PackedVector3Array = []
var _part: float = 0.0
var _part_target: float = 0.0
## Points in skeleton rest space (top row first), now and a step ago (world).
var _rest: PackedVector3Array = []
var _pos: PackedVector3Array = []
var _prev: PackedVector3Array = []
## The top row: bone index and offset in that bone's space per column.
var _pin_bones: PackedInt32Array = []
var _pin_offsets: PackedVector3Array = []
## Distance constraints: point pairs, rest length, stiffness.
var _link_a: PackedInt32Array = []
var _link_b: PackedInt32Array = []
var _link_length: PackedFloat32Array = []
var _link_stiffness: PackedFloat32Array = []
## Colliders: bone, tip bone (-1 = sphere), radius, sphere offset in bone space.
var _collider_bones: PackedInt32Array = []
var _collider_tips: PackedInt32Array = []
var _collider_radii: PackedFloat32Array = []
var _collider_offsets: PackedVector3Array = []
## 1 for an arm (cloth kept on its outside), 0 otherwise.
var _collider_arms: PackedByteArray = []
## Collider segments this step, in the world.
var _segment_a: PackedVector3Array = []
var _segment_b: PackedVector3Array = []
## Colliders near the cloth this step (indices into the collider arrays).
var _near_colliders: PackedInt32Array = []
## Follows the body (a child of the skeleton, the cloak itself is top level)
## and says whether the cape could be on screen; it is not stepped while not.
var _on_screen: VisibleOnScreenNotifier3D
var _anchor: int = -1
var _last_anchor: Vector3
var _indices: PackedInt32Array = []
var _colors: PackedColorArray = []
var _uvs: PackedVector2Array = []
var _sheet: ArrayMesh
var _built: bool = false


## A cape cut from [param cloak_data] for [param on_skeleton]. Add it as a
## child of the skeleton.
static func create(cloak_data: ClothCloakData, on_skeleton: Skeleton3D) -> ClothCloak:
	var cloak := ClothCloak.new()
	cloak.name = "ClothCloak"
	cloak.data = cloak_data
	cloak.rig = on_skeleton
	return cloak


func _ready() -> void:
	if rig == null:
		rig = get_parent() as Skeleton3D
	if data == null or rig == null or rig.find_bone(ANCHOR_BONE) == -1:
		push_warning("ClothCloak: needs ClothCloakData and a humanoid Skeleton3D")
		return
	top_level = true
	global_transform = Transform3D.IDENTITY
	_anchor = rig.find_bone(ANCHOR_BONE)
	_columns = data.columns
	_rest = rest_points(data, rig)
	_rest_parted = rest_points(data, rig, 1.0)
	_rows = _rest.size() / _columns
	_pinned = pinned_rows(data, rig) * _columns
	_build_sheet()
	_build_links()
	_build_pins()
	_build_colliders()
	_on_screen = VisibleOnScreenNotifier3D.new()
	_on_screen.name = "ClothCloakOnScreen"
	_on_screen.aabb = AABB(Vector3(-1.5, -0.2, -1.5), Vector3(3.0, 2.4, 3.0))
	rig.add_child.call_deferred(_on_screen)
	_built = true
	reset()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_on_screen):
		_on_screen.queue_free()


func _physics_process(delta: float) -> void:
	if not _built:
		return
	step(delta)


## Hangs the cape afresh where the body is now, at rest.
func reset() -> void:
	if not _built:
		return
	var anchor_rest := rig.get_bone_global_rest(_anchor)
	var posed := _bone_world(_anchor) * anchor_rest.affine_inverse()
	for i in _rest.size():
		_pos[i] = posed * _rest[i].lerp(_rest_parted[i], _part)
	_prev = _pos.duplicate()
	_last_anchor = _bone_world(_anchor).origin
	_update_mesh()


## Advances the cloth by [param delta] seconds and redraws it.
func step(delta: float) -> void:
	var anchor := _bone_world(_anchor).origin
	var travel := anchor - _last_anchor
	if travel.length() > TELEPORT_DISTANCE:
		reset()
		return
	_last_anchor = anchor
	if not simulate_off_screen and _on_screen != null and not _on_screen.is_on_screen():
		# Nobody sees it: carry it along unchanged instead of solving.
		for i in _pos.size():
			_pos[i] += travel
			_prev[i] += travel
		return
	_ease_part(delta)
	_integrate(delta, travel * (1.0 - data.world_inertia))
	_place_pins()
	_place_colliders()
	_cull_colliders()
	for i in data.iterations:
		_relax()
	# Colliders last, so the drawn cloth is never inside the body.
	_collide()
	_update_mesh()


## Throws the cloak back into a cape behind the arms (a weapon is out), or
## lets it close round the body again. It eases there over a fraction of a
## second; [param at_once] jumps there and hangs it afresh.
func set_parted(parted: bool, at_once: bool = false) -> void:
	_part_target = 1.0 if parted else 0.0
	if at_once:
		_part = _part_target
		_set_link_lengths()
		reset()


## How far the cloak is thrown back now, 0 (closed) to 1 (a cape).
func get_part() -> float:
	return _part


## The cloth's points in the world (top row first, [member ClothCloakData.columns] per row).
func get_points() -> PackedVector3Array:
	return _pos


## How many of [method get_points] (the first ones) are pinned to the body.
func get_pinned_count() -> int:
	return _pinned


## Collider segments this step in the world: [start, end, radius] each (a
## sphere has start == end).
func get_colliders() -> Array:
	var colliders := []
	for i in _collider_radii.size():
		colliders.append([_segment_a[i], _segment_b[i], _collider_radii[i]])
	return colliders


## The cape's points in [param on_skeleton]'s rest space, top row first: a
## sheet whose top edge curves round the back of the neck between the
## shoulders and which widens and stands off the back towards the hem. With
## a hood it is fixed under the hood's mantle (ClothHood.cape_anchor): a
## row under its middle tier, then the cut from just inside the bottom
## tier's edge (the first [method pinned_rows] rows are pinned). [param parted] 0 to 1 sweeps it
## back from [member ClothCloakData.top_wrap_degrees] to
## [member ClothCloakData.parted_wrap_degrees], a cape behind the arms.
static func rest_points(
	cloak_data: ClothCloakData, on_skeleton: Skeleton3D, parted: float = 0.0
) -> PackedVector3Array:
	var hips := _rest_origin(on_skeleton, &"Hips")
	var neck := _rest_origin(on_skeleton, &"Neck")
	var left_arm := _rest_origin(on_skeleton, &"LeftUpperArm")
	var right_arm := _rest_origin(on_skeleton, &"RightUpperArm")
	var body_scale := hips.y / REFERENCE_HIP_HEIGHT
	# The top edge lies over the shoulder blades, most of the way from the
	# arm joints up to the neck.
	var top_y := lerpf((left_arm.y + right_arm.y) * 0.5, neck.y, 0.7)
	var hem_y := hips.y * cloak_data.hem_height
	var half_width := absf(left_arm.x - right_arm.x) * 0.5 * cloak_data.top_width
	var top_depth := 0.14 * body_scale
	var closed := deg_to_rad(cloak_data.top_wrap_degrees)
	var hooded := cloak_data.hood and ClothHood.fits(on_skeleton)
	# Parted, it is swept back round the shoulders.
	var wrap := lerpf(closed, deg_to_rad(cloak_data.parted_wrap_degrees), parted)
	var points := PackedVector3Array()
	if hooded:
		# Fixed under the hood's mantle: a row under its middle tier, then
		# the hanging cut starts just inside the bottom tier's edge.
		for column in cloak_data.columns:
			var angle := lerpf(-wrap, wrap, float(column) / float(cloak_data.columns - 1))
			points.append(ClothHood.cape_anchor(cloak_data, on_skeleton, 0, angle))
	for row in cloak_data.rows:
		var v := float(row) / float(cloak_data.rows - 1)
		var spread := pow(v, 0.8)
		var radius_x := half_width * lerpf(1.0, cloak_data.flare, spread)
		var radius_z := top_depth + cloak_data.hem_depth * body_scale * spread
		var y := lerpf(top_y, hem_y, v)
		for column in cloak_data.columns:
			var angle := lerpf(-wrap, wrap, float(column) / float(cloak_data.columns - 1))
			var point := Vector3(sin(angle) * radius_x, y, neck.z - cos(angle) * radius_z)
			if hooded:
				# Hang from under the mantle, easing into the cut below.
				var top := Vector3(sin(angle) * half_width, top_y, neck.z - cos(angle) * top_depth)
				var edge := ClothHood.cape_anchor(cloak_data, on_skeleton, 1, angle)
				point += (edge - top) * pow(1.0 - v, 2.0)
			points.append(point)
	return points


## How many rows of the cut for [param on_skeleton] are pinned: the top
## edge, or with a hood both rows fixed under the mantle.
static func pinned_rows(cloak_data: ClothCloakData, on_skeleton: Skeleton3D) -> int:
	return 2 if cloak_data.hood and ClothHood.fits(on_skeleton) else 1


static func _rest_origin(on_skeleton: Skeleton3D, bone: StringName) -> Vector3:
	var index := on_skeleton.find_bone(bone)
	return on_skeleton.get_bone_global_rest(index).origin if index != -1 else Vector3.ZERO


func _bone_world(bone: int) -> Transform3D:
	return rig.global_transform * rig.get_bone_global_pose(bone)


## The upper body's axes in the world as posed now: X the body's left, Y
## up, Z its front (a humanoid's rest axes, turned as the upper chest is).
func _body_basis() -> Basis:
	var turn := rig.get_bone_global_pose(_anchor).basis * rig.get_bone_global_rest(_anchor).basis.inverse()
	return (rig.global_transform.basis * turn).orthonormalized()


func _build_sheet() -> void:
	var count := _rest.size()
	_pos.resize(count)
	_prev.resize(count)
	for row in _rows:
		var v := float(row) / float(_rows - 1)
		for column in _columns:
			# Vertex colours reach the shader as they are: linear.
			_colors.append(data.top_color.lerp(data.hem_color, v).srgb_to_linear())
			_uvs.append(Vector2(float(column) / float(_columns - 1), v))
	for row in _rows - 1:
		for column in _columns - 1:
			var a := row * _columns + column
			var c := a + _columns
			_indices.append_array([a, a + 1, c, a + 1, c + 1, c])
	# Faces must look away from the back (-Z in a humanoid's rest pose).
	var middle := (_rows / 2) * _columns + _columns / 2
	var face := (_rest[middle + 1] - _rest[middle]).cross(_rest[middle + _columns] - _rest[middle])
	if face.z > 0.0:
		for i in range(0, _indices.size(), 3):
			var swap := _indices[i + 1]
			_indices[i + 1] = _indices[i + 2]
			_indices[i + 2] = swap
	_sheet = ArrayMesh.new()
	mesh = _sheet
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if material_override == null:
		var material := StandardMaterial3D.new()
		material.resource_name = "cloak_linen"
		material.vertex_color_use_as_albedo = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material_override = material


func _build_links() -> void:
	var bend := data.bend_stiffness
	for row in _rows:
		for column in _columns:
			var i := row * _columns + column
			if column + 1 < _columns:
				_link(i, i + 1, 1.0)
			if row + 1 < _rows:
				_link(i, i + _columns, 1.0)
			if column + 1 < _columns and row + 1 < _rows:
				_link(i, i + _columns + 1, 0.6)
				_link(i + 1, i + _columns, 0.6)
			if column + 2 < _columns:
				_link(i, i + 2, bend)
			if row + 2 < _rows:
				_link(i, i + _columns * 2, bend)


func _link(a: int, b: int, stiffness: float) -> void:
	if stiffness <= 0.0:
		return
	_link_a.append(a)
	_link_b.append(b)
	_link_length.append(_rest[a].distance_to(_rest[b]))
	_link_length_closed.append(_rest[a].distance_to(_rest[b]))
	_link_length_parted.append(_rest_parted[a].distance_to(_rest_parted[b]))
	_link_stiffness.append(stiffness)


func _build_pins() -> void:
	var left := rig.find_bone(&"LeftShoulder")
	var right := rig.find_bone(&"RightShoulder")
	var hooded := _pinned > _columns
	for i in _pinned:
		var u := float(i % _columns) / float(_columns - 1)
		# The middle of the back follows the upper chest, the ends the
		# shoulders (+X is the body's left in a humanoid rest pose). Under a
		# hood everything pinned rides on the upper chest, as the hood's neck
		# ring does, so the two never part.
		var bone := _anchor
		if absf(u - 0.5) > 0.3 and not hooded:
			bone = left if _rest[i].x > 0.0 else right
			if bone == -1:
				bone = _anchor
		_pin_bones.append(bone)
		var to_bone := rig.get_bone_global_rest(bone).affine_inverse()
		_pin_offsets.append(to_bone * _rest[i])
		_pin_offsets_parted.append(to_bone * _rest_parted[i])


func _build_colliders() -> void:
	var body_scale := _rest_origin(rig, &"Hips").y / REFERENCE_HIP_HEIGHT
	for entry: Array in COLLIDERS:
		var bone := rig.find_bone(entry[0])
		var tip := rig.find_bone(entry[1]) if entry[1] != &"" else -1
		if bone == -1 or (entry[1] != &"" and tip == -1):
			continue
		_collider_bones.append(bone)
		_collider_tips.append(tip)
		_collider_arms.append(1 if entry[3] else 0)
		_collider_radii.append(float(data.get(entry[2])) * body_scale + data.thickness)
		# The seat sticks out behind and under the hip joint.
		var offset := Vector3(0.0, -0.02, -0.03) * body_scale if tip == -1 else Vector3.ZERO
		var rest := rig.get_bone_global_rest(bone)
		_collider_offsets.append(rest.basis.inverse() * offset)
	_segment_a.resize(_collider_radii.size())
	_segment_b.resize(_collider_radii.size())


func _ease_part(delta: float) -> void:
	if is_equal_approx(_part, _part_target):
		return
	_part = move_toward(_part, _part_target, delta / maxf(data.part_seconds, 0.01))
	_set_link_lengths()


func _set_link_lengths() -> void:
	for k in _link_length.size():
		_link_length[k] = lerpf(_link_length_closed[k], _link_length_parted[k], _part)


func _integrate(delta: float, carry: Vector3) -> void:
	var fall := Vector3(0.0, -data.gravity * delta * delta, 0.0)
	var keep := 1.0 - data.damping
	var pos := _pos
	var prev := _prev
	for i in range(_pinned, pos.size()):
		var p := pos[i]
		var velocity := (p - prev[i]) * keep
		prev[i] = p + carry
		pos[i] = p + velocity + fall + carry
	_pos = pos
	_prev = prev


func _place_pins() -> void:
	for i in _pinned:
		_pos[i] = _bone_world(_pin_bones[i]) * _pin_offsets[i].lerp(_pin_offsets_parted[i], _part)


func _place_colliders() -> void:
	for i in _collider_radii.size():
		var start := _bone_world(_collider_bones[i])
		_segment_a[i] = start * _collider_offsets[i]
		var tip := _collider_tips[i]
		_segment_b[i] = _bone_world(tip).origin if tip != -1 else _segment_a[i]
		if _collider_arms[i] and rig.get_bone_name(tip).ends_with("Hand"):
			_segment_b[i] += (_segment_b[i] - start.origin) * HAND_REACH


## Keeps the colliders whose capsule can reach the cloth's bounds this step
## (an arm held out in front or overhead is skipped).
func _cull_colliders() -> void:
	_near_colliders.clear()
	var bounds := AABB(_pos[0], Vector3.ZERO)
	for p in _pos:
		bounds = bounds.expand(p)
	bounds = bounds.grow(0.1)
	for c in _collider_radii.size():
		var reach := AABB(_segment_a[c], Vector3.ZERO).expand(_segment_b[c]).grow(_collider_radii[c])
		if reach.intersects(bounds):
			_near_colliders.append(c)


## One pass over every distance constraint. Hot: works on local copies of
## the arrays (GDScript reads locals much faster than members).
func _relax() -> void:
	var pos := _pos
	var link_a := _link_a
	var link_b := _link_b
	var lengths := _link_length
	var stiffness := _link_stiffness
	var pinned := _pinned
	for k in link_a.size():
		var a := link_a[k]
		var b := link_b[k]
		var pa := pos[a]
		var d := pos[b] - pa
		var length := d.length()
		if length < 0.000001:
			continue
		var correction := d * ((length - lengths[k]) / length * stiffness[k])
		if a < pinned:
			pos[b] -= correction
		elif b < pinned:
			pos[a] = pa + correction
		else:
			correction *= 0.5
			pos[a] = pa + correction
			pos[b] -= correction
	_pos = pos


## Pushes the cloth out of the near colliders and above the floor.
func _collide() -> void:
	var pos := _pos
	var pinned := _pinned
	var count := pos.size()
	# Closed round the body, arms keep the cloth on their outside; thrown
	# back, the arms are out in front of it and push it like anything else.
	var arms_inside := _part < 0.5 and not _collider_radii.is_empty()
	var axis_a := _segment_a[0] if arms_inside else Vector3.ZERO
	var axis := (_segment_b[0] - axis_a) if arms_inside else Vector3.ZERO
	# An arm reaching forward goes out through the cloak's open front.
	var forward := _body_basis().z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.ZERO
	for c in _near_colliders:
		var a := _segment_a[c]
		var ab := _segment_b[c] - a
		var ab_squared := ab.length_squared()
		var radius := _collider_radii[c]
		var radius_squared := radius * radius
		var low := minf(a.y, a.y + ab.y) - radius
		var high := maxf(a.y, a.y + ab.y) + radius
		var outer := arms_inside and _collider_arms[c] == 1
		if outer:
			low -= ARM_SHADOW
			high += ARM_SHADOW
		for i in range(pinned, count):
			var p := pos[i]
			if p.y < low or p.y > high:
				continue
			var closest := a
			if ab_squared > 0.0:
				closest = a + ab * clampf((p - a).dot(ab) / ab_squared, 0.0, 1.0)
			var out := p - closest
			if outer:
				# Outward: level, from the torso's axis through the arm.
				var core := axis_a
				if axis.length_squared() > 0.0:
					core = axis_a + axis * clampf((closest - axis_a).dot(axis) / axis.length_squared(), 0.0, 1.0)
				var away := closest - core
				away.y = 0.0
				# An arm held out sideways points the way out itself: the
				# cloth just collides with it then.
				var across := 1.0
				if ab_squared > 0.0 and away.length_squared() > 0.0:
					across = 1.0 - absf(away.normalized().dot(ab.normalized()))
				if (
					away.length_squared() > 0.0025
					and across > 0.5
					and away.normalized().dot(forward) < FORWARD_LIMIT
				):
					away = away.normalized()
					var along := out.dot(away)
					var lateral := out - away * along
					var lateral_squared := lateral.length_squared()
					if lateral_squared < radius_squared and along > -ARM_SHADOW:
						var surface := sqrt(radius_squared - lateral_squared)
						if along < surface:
							pos[i] = closest + lateral + away * surface
					continue
			var distance_squared := out.length_squared()
			if distance_squared < radius_squared and distance_squared > 0.0000001:
				pos[i] = closest + out * (radius / sqrt(distance_squared))
	_keep_round_the_back(pos, pinned)
	var floor_y := rig.global_position.y + data.thickness
	for i in range(pinned, count):
		if pos[i].y < floor_y:
			pos[i].y = floor_y
	_pos = pos


## Keeps the cape round the back: a point that has swung further round the
## body than [constant FRONT_SLACK] past the cut's own wrap (a fast turn can
## whip it round to the front, where the arms would then hold it) is turned
## back round the torso's axis, at the same height and distance.
func _keep_round_the_back(pos: PackedVector3Array, pinned: int) -> void:
	if _collider_radii.is_empty():
		return
	var wrap := lerpf(deg_to_rad(data.top_wrap_degrees), deg_to_rad(data.parted_wrap_degrees), _part)
	var limit := minf(wrap + FRONT_SLACK, deg_to_rad(165.0))
	var basis := _body_basis()
	var right := basis.x
	var back := -basis.z
	right.y = 0.0
	back.y = 0.0
	if right.length_squared() < 0.0001 or back.length_squared() < 0.0001:
		return
	right = right.normalized()
	back = back.normalized()
	var axis_a := _segment_a[0]
	var axis := _segment_b[0] - axis_a
	var axis_squared := axis.length_squared()
	for i in range(pinned, pos.size()):
		var p := pos[i]
		var core := axis_a
		if axis_squared > 0.0:
			core = axis_a + axis * clampf((p - axis_a).dot(axis) / axis_squared, 0.0, 1.0)
		var flat := p - core
		flat.y = 0.0
		var distance := flat.length()
		if distance < 0.01:
			continue
		var angle := atan2(flat.dot(right), flat.dot(back))
		if absf(angle) <= limit:
			continue
		var turned := signf(angle) * limit
		var target := (back * cos(turned) + right * sin(turned)) * distance
		pos[i] = Vector3(core.x + target.x, p.y, core.z + target.z)


func _update_mesh() -> void:
	var normals := PackedVector3Array()
	normals.resize(_pos.size())
	for i in range(0, _indices.size(), 3):
		var a := _indices[i]
		var b := _indices[i + 1]
		var c := _indices[i + 2]
		var face := (_pos[b] - _pos[a]).cross(_pos[c] - _pos[a])
		normals[a] += face
		normals[b] += face
		normals[c] += face
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _pos
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _indices
	_sheet.clear_surfaces()
	_sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
