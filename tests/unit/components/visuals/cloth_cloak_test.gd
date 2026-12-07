extends GdUnitTestSuite
## The linen cloak as runtime cloth: cut to each body, pinned to the upper
## back and shoulders, kept out of the body by the bone colliders, carried
## along when the wearer moves and hung afresh after a teleport.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const FEMALE := preload("res://entities/void_creature/generic_void_female.tres")
const CAPE := preload("res://items/equipment/linen_hooded_cape.tres")
const CLOAK := EquipmentComponent.Slot.CLOAK
const STEP := 1.0 / 60.0


func _wear(female: bool = false) -> Array:
	var creature := VOID.instantiate() as VoidCreature
	if female:
		creature.data = FEMALE
	add_child(creature)
	creature.clothing.set_worn(CLOAK, CAPE)
	var cloak := creature.clothing.get_slot_nodes(CLOAK)[0] as ClothCloak
	cloak.simulate_off_screen = true
	cloak.set_physics_process(false)
	return [creature, cloak]


func _settle(cloak: ClothCloak, steps: int = 90) -> void:
	for i in steps:
		cloak.step(STEP)


## The deepest any free point sits inside a collider (0 = none inside).
func _deepest(cloak: ClothCloak) -> float:
	var points := cloak.get_points()
	var deepest := 0.0
	for collider: Array in cloak.get_colliders():
		var a: Vector3 = collider[0]
		var ab: Vector3 = collider[1] - a
		for i in range(cloak.get_pinned_count(), points.size()):
			var t := 0.0
			if ab.length_squared() > 0.0:
				t = clampf((points[i] - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			deepest = maxf(deepest, float(collider[2]) - points[i].distance_to(a + ab * t))
	return deepest


func test_cape_is_cut_to_each_body() -> void:
	var widths := []
	for female in [false, true]:
		var worn := _wear(female)
		var cloak: ClothCloak = worn[1]
		var skeleton := cloak.rig
		var rest := ClothCloak.rest_points(CAPE.cloth, skeleton)
		var columns := CAPE.cloth.columns
		# Under the hood: fixed under the mantle's middle tier, then the
		# hanging cut from just inside the bottom tier's edge; both pinned.
		assert_int(ClothCloak.pinned_rows(CAPE.cloth, skeleton)).is_equal(2)
		assert_int(rest.size()).is_equal(columns * (CAPE.cloth.rows + 1))
		assert_int(cloak.get_pinned_count()).is_equal(columns * 2)
		var hips := skeleton.get_bone_global_rest(skeleton.find_bone(&"Hips")).origin
		var head := skeleton.get_bone_global_rest(skeleton.find_bone(&"Head")).origin
		var neck := skeleton.get_bone_global_rest(skeleton.find_bone(&"Neck")).origin
		var wrap := deg_to_rad(CAPE.cloth.top_wrap_degrees)
		for column in columns:
			var angle := lerpf(-wrap, wrap, float(column) / float(columns - 1))
			for row in 2:
				var anchor := ClothHood.cape_anchor(CAPE.cloth, skeleton, row, angle)
				assert_float(rest[row * columns + column].distance_to(anchor)).is_less(0.0001)
			assert_float(rest[column].y).is_between(hips.y, head.y)
			# Out of sight: inside the tier over it.
			var tier := ClothHood.mantle_point(CAPE.cloth, skeleton, 2, 0.9, angle)
			var under := rest[columns + column]
			assert_float(Vector2(under.x, under.z - neck.z).length()).is_less(
				Vector2(tier.x, tier.z - neck.z).length()
			)
		# The hem hangs below the hips and further back than the shoulders.
		var hem := rest[rest.size() - columns / 2 - 1]
		var back := rest[columns + columns / 2]
		assert_float(hem.y).is_less(hips.y)
		assert_float(hem.z).is_less(back.z)
		widths.append(back.distance_to(rest[columns]))
		worn[0].free()
	# The female body's narrower shoulders make a narrower cape.
	assert_float(widths[1]).is_less(widths[0])


func test_cloth_hangs_from_the_pins_and_stays_out_of_the_body() -> void:
	for female in [false, true]:
		var worn := _wear(female)
		var cloak: ClothCloak = worn[1]
		var pinned := cloak.get_pinned_count()
		var top := cloak.get_points().slice(0, pinned)
		_settle(cloak)
		var points := cloak.get_points()
		for i in pinned:
			assert_float(points[i].distance_to(top[i])).is_less(0.001)
		assert_float(_deepest(cloak)).is_less(0.005)
		# The sheet has fallen into a hang: the hem is under the top edge.
		var middle := CAPE.cloth.columns / 2
		assert_float(points[points.size() - middle - 1].y).is_less(points[middle].y - 0.5)
		worn[0].free()


func test_cloth_keeps_its_length() -> void:
	var worn := _wear()
	var cloak: ClothCloak = worn[1]
	var columns := CAPE.cloth.columns
	var rest := ClothCloak.rest_points(CAPE.cloth, cloak.rig)
	var rows := rest.size() / columns
	var rest_length := 0.0
	for row in rows - 1:
		rest_length += rest[row * columns].distance_to(rest[(row + 1) * columns])
	_settle(cloak)
	var points := cloak.get_points()
	var length := 0.0
	for row in rows - 1:
		length += points[row * columns].distance_to(points[(row + 1) * columns])
	assert_float(length).is_between(rest_length * 0.9, rest_length * 1.1)
	worn[0].free()


func test_cape_comes_along_when_the_wearer_moves() -> void:
	var worn := _wear()
	var creature: VoidCreature = worn[0]
	var cloak: ClothCloak = worn[1]
	_settle(cloak, 30)
	var before := _centre(cloak.get_points())
	for i in 60:
		creature.global_position.x += 0.02
		cloak.step(STEP)
	_settle(cloak, 60)
	assert_float(_centre(cloak.get_points()).x - before.x).is_between(1.1, 1.3)
	assert_float(_deepest(cloak)).is_less(0.005)
	creature.free()


func test_a_teleport_hangs_the_cape_afresh() -> void:
	var worn := _wear()
	var creature: VoidCreature = worn[0]
	var cloak: ClothCloak = worn[1]
	_settle(cloak, 30)
	creature.global_position += Vector3(20.0, 0.0, -5.0)
	cloak.step(STEP)
	var centre := _centre(cloak.get_points())
	assert_float(Vector2(centre.x, centre.z).distance_to(Vector2(20.0, -5.0))).is_less(0.5)
	creature.free()


func test_cape_never_goes_under_the_ground() -> void:
	var data := CAPE.cloth.duplicate() as ClothCloakData
	data.hem_height = -0.5
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	var skeleton := creature.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var cloak := ClothCloak.create(data, skeleton)
	cloak.simulate_off_screen = true
	skeleton.add_child(cloak)
	cloak.set_physics_process(false)
	_settle(cloak, 30)
	for point in cloak.get_points():
		assert_float(point.y).is_greater_equal(skeleton.global_position.y)
	creature.free()


func _centre(points: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for point in points:
		sum += point
	return sum / points.size()


func test_hood_is_cut_round_the_head_and_follows_it() -> void:
	for female in [false, true]:
		var worn := _wear(female)
		var skeleton: Skeleton3D = (worn[1] as ClothCloak).rig
		var head := skeleton.get_bone_global_rest(skeleton.find_bone(&"Head")).origin
		var top := skeleton.get_bone_global_rest(skeleton.find_bone(&"mixamorig_HeadTop_End")).origin
		var up := ClothHood.rest_points(CAPE.cloth, skeleton, true)
		# The hood's lowest row is its neck ring, and the top tier starts
		# just outside it.
		var last := up.slice((ClothHood.DOWN - 1) * ClothHood.AROUND, ClothHood.DOWN * ClothHood.AROUND)
		var on_ring := ClothHood.neck_ring_point(CAPE.cloth, skeleton, 0.0)
		assert_float(absf(last[0].y - on_ring.y)).is_less(0.0001)
		assert_float(ClothHood.mantle_point(CAPE.cloth, skeleton, 0, 0.0, 0.0).z).is_less(on_ring.z)
		# The tiers step out and down over the shoulders, one under the next.
		var side := PI * 0.5
		for tier in range(1, ClothHood.TIERS):
			var edge := ClothHood.mantle_point(CAPE.cloth, skeleton, tier, 1.0, side)
			var above := ClothHood.mantle_point(CAPE.cloth, skeleton, tier - 1, 1.0, side)
			assert_float(edge.x).is_greater(above.x)
			assert_float(edge.y).is_less(above.y)
			var start := ClothHood.mantle_point(CAPE.cloth, skeleton, tier, 0.0, side)
			assert_float(start.y).is_greater(above.y)
		# The crown is above the top of the skull, and nothing of the shell
		# crosses the face, from the chin up to the brow.
		var brow := lerpf(head.y, top.y, 0.5)
		var highest := -INF
		for i in ClothHood.DOWN * ClothHood.AROUND:
			highest = maxf(highest, up[i].y)
			if up[i].z > head.z + 0.04 and up[i].y > head.y - 0.06 and up[i].y < brow:
				assert_float(absf(up[i].x)).is_greater(0.04)
		assert_float(highest).is_greater(top.y)
		# The first row is the very top of the crown: its points meet in a
		# line down the middle, so there is no hole there to see the head.
		for column in ClothHood.AROUND:
			assert_float(absf(up[column].x)).is_less(0.0001)
		# Lowered, the hood lies behind the back below the neck's top.
		var down := ClothHood.rest_points(CAPE.cloth, skeleton, false)
		var neck := skeleton.get_bone_global_rest(skeleton.find_bone(&"Neck")).origin
		for i in down.size():
			assert_float(down[i].z).is_less(neck.z - 0.1)
			assert_float(down[i].y).is_less(head.y)
		# Raised, the shell is weighted to the head down to its neck ring,
		# the mantle to the chest and collarbones.
		var mesh := ClothHood.build_mesh(CAPE.cloth, skeleton, true)
		var arrays := mesh.surface_get_arrays(0)
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		assert_float(weights[0]).is_equal_approx(1.0, 0.001)
		assert_float(weights[(up.size() - 1) * 4]).is_equal_approx(0.0, 0.001)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		assert_int(vertices.size()).is_equal(
			up.size() + ClothHood.TIERS * ClothHood.TIER_LEVELS.size() * ClothHood.MANTLE_AROUND
		)
		for i in range(up.size(), vertices.size()):
			assert_int(bones[i * 4]).is_not_equal(0)
			assert_float(weights[i * 4] + weights[i * 4 + 1]).is_equal_approx(1.0, 0.001)
		worn[0].free()


func test_buckle_closes_the_mantle_at_the_throat() -> void:
	for female in [false, true]:
		var worn := _wear(female)
		var skeleton: Skeleton3D = (worn[1] as ClothCloak).rig
		var buckle := ClothHood.buckle_point(CAPE.cloth, skeleton)
		var neck := skeleton.get_bone_global_rest(skeleton.find_bone(&"Neck")).origin
		var head := skeleton.get_bone_global_rest(skeleton.find_bone(&"Head")).origin
		# In the middle of the throat, on the front of the top tier.
		assert_float(absf(buckle.x)).is_less(0.005)
		assert_float(buckle.z).is_greater(neck.z + 0.1)
		assert_float(buckle.y).is_less(head.y)
		assert_float(buckle.z).is_greater(ClothHood.mantle_point(CAPE.cloth, skeleton, 0, 0.35, PI).z)
		var mesh := ClothHood.build_clasp_mesh(CAPE.cloth, skeleton)
		var arrays := mesh.surface_get_arrays(0)
		assert_int((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()).is_greater(0)
		assert_int((arrays[Mesh.ARRAY_BONES] as PackedInt32Array).size()).is_equal(
			(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 4
		)
		worn[0].free()


func test_parted_cut_sweeps_the_front_edges_back() -> void:
	var worn := _wear()
	var skeleton: Skeleton3D = (worn[1] as ClothCloak).rig
	var columns := CAPE.cloth.columns
	var closed := ClothCloak.rest_points(CAPE.cloth, skeleton)
	var parted := ClothCloak.rest_points(CAPE.cloth, skeleton, 1.0)
	assert_int(parted.size()).is_equal(closed.size())
	# The front edges go back round the shoulders, behind the arms.
	var arm := skeleton.get_bone_global_rest(skeleton.find_bone(&"LeftUpperArm")).origin
	for row in closed.size() / columns:
		var edge := row * columns
		assert_float(parted[edge].z).is_less(closed[edge].z)
	assert_float(parted[columns * 4].z).is_less(arm.z + 0.05)
	worn[0].free()


func test_arms_at_the_sides_stay_inside_the_closed_cloak() -> void:
	var worn := _wear()
	var cloak: ClothCloak = worn[1]
	var rig := cloak.rig
	var arms := [rig.find_bone(&"LeftUpperArm"), rig.find_bone(&"RightUpperArm")]
	for i in 120:
		# Arms hanging down by the sides (the rest pose holds them out).
		for side in 2:
			# Turned down about the body's front-back axis, in skeleton space.
			var tilt := Quaternion(Vector3.BACK, deg_to_rad(-70.0 if side == 0 else 70.0))
			var parent := rig.get_bone_parent(arms[side])
			var parent_rotation := rig.get_bone_global_pose(parent).basis.get_rotation_quaternion()
			var rest := rig.get_bone_global_rest(arms[side]).basis.get_rotation_quaternion()
			rig.set_bone_pose_rotation(arms[side], parent_rotation.inverse() * tilt * rest)
		cloak.step(STEP)
	assert_float(_deepest(cloak)).is_less(0.005)
	# Level with each elbow, the cloth beside the arm is outside it.
	var points := cloak.get_points()
	var checked := 0
	for side in 2:
		var elbow := (rig.global_transform * rig.get_bone_global_pose(arms[side] + 1)).origin
		var shoulder := (rig.global_transform * rig.get_bone_global_pose(arms[side])).origin
		assert_float(elbow.y).is_less(shoulder.y - 0.1)
		for i in range(cloak.get_pinned_count(), points.size()):
			var p := points[i]
			if absf(p.y - elbow.y) < 0.08 and absf(p.z - elbow.z) < 0.08:
				assert_float(absf(p.x)).is_greater(absf(elbow.x))
				checked += 1
	assert_int(checked).is_greater(0)
	worn[0].free()
