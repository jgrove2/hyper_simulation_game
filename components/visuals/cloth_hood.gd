class_name ClothHood
extends RefCounted
## The hood of a cloth cape (ClothCloakData.hood): a linen shell round the
## head, open at the face, that runs down into a short mantle over the
## shoulders. The cape hangs from the mantle's outer edge, so hood, mantle
## and cape read as one cloak. Built in code from the skeleton's rest
## pose like ClothCloak, so it fits every body, and skinned to it:
## - hood up: the shell follows the Head bone and the mantle the upper chest,
##   blended up the neck, so the head turns inside it without poking out;
##   its crown is loose and flops back and down behind the head;
## - hood down: the shell lies flat on the upper back as a rounded pouch and
##   rides on the upper chest, the mantle as when it is up.
## It is not simulated: ClothingVisualComponent puts it on every model copy
## like any skinned garment, and swaps it when the hood goes up or down.

## Skin binds, in this order (ARRAY_BONES indices).
const BONES: Array[StringName] = [&"Head", &"UpperChest"]
## Points round the head (face opening excluded) and from crown to neck.
const AROUND := 17
const DOWN := 9
## Rows of the mantle from the neck ring out over the shoulders.
const MANTLE := 3


## A skinned MeshInstance3D of the hood for [param on_skeleton], up or down.
## Add it as a child of that skeleton.
static func create(data: ClothCloakData, on_skeleton: Skeleton3D, up: bool) -> MeshInstance3D:
	var hood := MeshInstance3D.new()
	hood.name = "ClothHood"
	hood.mesh = build_mesh(data, on_skeleton, up)
	var skin := Skin.new()
	for bone in BONES:
		var index := on_skeleton.find_bone(bone)
		skin.add_named_bind(bone, on_skeleton.get_bone_global_rest(index).affine_inverse())
	hood.skin = skin
	return hood


## Whether [param on_skeleton] has the bones a hood needs.
static func fits(on_skeleton: Skeleton3D) -> bool:
	for bone in BONES + [&"Neck", &"LeftUpperArm", &"RightUpperArm", &"Hips"]:
		if on_skeleton.find_bone(bone) == -1:
			return false
	return true


## The hood's points in [param on_skeleton]'s rest space, crown row first:
## [constant AROUND] across, [constant DOWN] + [constant MANTLE] rows.
static func rest_points(data: ClothCloakData, on_skeleton: Skeleton3D, up: bool) -> PackedVector3Array:
	var head := _rest(on_skeleton, &"Head")
	var neck := _rest(on_skeleton, &"Neck")
	var scale := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT
	var size := scale * data.hood_size
	# Close round the skull and set a little forward, so its rim stands just
	# ahead of the face; the crown is soft and flops back and down.
	var centre := head + Vector3(0.0, 0.045 * size, data.hood_reach * size)
	var radius := Vector3(0.12, 0.14, 0.135) * size
	var opening := deg_to_rad(data.hood_opening_degrees)
	var lowest := deg_to_rad(-38.0)
	var points := PackedVector3Array()
	for row in DOWN:
		var elevation := lerpf(deg_to_rad(84.0), lowest, float(row) / float(DOWN - 1))
		# The face opening is an oval: it closes above the brow, so the top
		# of the hood is whole over the forehead
		# (full width up to 20 degrees above the skull's middle, shut by 50).
		var gap := opening * sqrt(clampf((0.76 - sin(elevation)) / 0.42, 0.0, 1.0))
		for column in AROUND:
			var azimuth := lerpf(-PI + gap, PI - gap, float(column) / float(AROUND - 1))
			var back := maxf(0.0, cos(azimuth))
			var front := maxf(0.0, -cos(azimuth))
			var high := maxf(0.0, sin(elevation))
			# The front of the crown hangs a little over the brow.
			var brow := front * front * high * data.hood_overhang * size
			var point := Vector3(
				radius.x * cos(elevation) * sin(azimuth),
				radius.y * sin(elevation) - brow * 0.4,
				-radius.z * cos(elevation) * cos(azimuth) + brow
			)
			# The loose crown flops back and down behind the head; the sag
			# spreads round the back so the top stays rounded from the front.
			point += Vector3(0.0, -0.6, -1.0) * sqrt(back) * high * high * data.hood_droop * size
			points.append(centre + point)
	if not up:
		points = _lowered(data, neck, scale)
	# The mantle: from the neck ring out over the shoulders, its front edges
	# falling in a V down the chest like a cowl. Its outer edge is where the
	# cape is pinned (mantle_edge), so the two read as one cloak.
	var ring := points.slice((DOWN - 1) * AROUND, DOWN * AROUND) if up else _neck_ring(
		data, on_skeleton
	)
	for row in MANTLE:
		var t := float(row + 1) / float(MANTLE)
		for column in AROUND:
			var azimuth := lerpf(-PI + opening, PI - opening, float(column) / float(AROUND - 1))
			var out := mantle_edge(data, on_skeleton, azimuth)
			var from := ring[column]
			points.append(from.lerp(out, t) + Vector3(0.0, sin(t * PI) * 0.04 * scale, 0.0))
	return points


## A point on the mantle's outer edge, [param azimuth] radians round from
## the middle of the back (+ towards the body's left): out past the
## shoulders, over a tunic's sleeves, and lower towards the front where the
## edges fall down the chest. ClothCloak hangs the cape from this edge.
static func mantle_edge(data: ClothCloakData, on_skeleton: Skeleton3D, azimuth: float) -> Vector3:
	var neck := _rest(on_skeleton, &"Neck")
	var left_arm := _rest(on_skeleton, &"LeftUpperArm")
	var right_arm := _rest(on_skeleton, &"RightUpperArm")
	var scale := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT
	var shoulder_y := lerpf((left_arm.y + right_arm.y) * 0.5, neck.y, 0.7)
	var shoulder_x := absf(left_arm.x - right_arm.x) * 0.5
	var front := maxf(0.0, -cos(azimuth))
	return Vector3(
		sin(azimuth) * (shoulder_x + 0.09 * scale) * (1.0 - 0.5 * front * front),
		shoulder_y - (0.015 + data.hood_cowl * front * front) * scale,
		neck.z - cos(azimuth) * (0.18 * scale) - 0.01 * scale
	)


## The hood's mesh: double-sided linen in the cape's top colour, skinned to
## [constant BONES].
static func build_mesh(data: ClothCloakData, on_skeleton: Skeleton3D, up: bool) -> ArrayMesh:
	var points := rest_points(data, on_skeleton, up)
	var neck := _rest(on_skeleton, &"Neck")
	var scale := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT
	var rows := DOWN + MANTLE
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in points.size():
		var row := i / AROUND
		# The mantle blends into the cape's top colour at its edge.
		var color := data.hood_color
		if row >= DOWN:
			color = data.hood_color.lerp(data.top_color, float(row - DOWN + 1) / float(MANTLE))
		colors.append(color.srgb_to_linear())
		var head := 0.0
		if up and row < DOWN:
			head = smoothstep(neck.y - 0.01 * scale, neck.y + 0.07 * scale, points[i].y)
		bones.append_array([0, 1, 0, 0])
		weights.append_array([head, 1.0 - head, 0.0, 0.0])
	var indices := PackedInt32Array()
	for row in rows - 1:
		# Hood down, the shell and the mantle are separate pieces.
		if not up and row == DOWN - 1:
			continue
		for column in AROUND - 1:
			var a := row * AROUND + column
			var c := a + AROUND
			indices.append_array([a, c, a + 1, a + 1, c, c + 1])
	var normals := PackedVector3Array()
	normals.resize(points.size())
	for i in range(0, indices.size(), 3):
		var face := (points[indices[i + 1]] - points[indices[i]]).cross(
			points[indices[i + 2]] - points[indices[i]]
		)
		for k in 3:
			normals[indices[i + k]] += face
	for i in normals.size():
		normals[i] = normals[i].normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var hood := ArrayMesh.new()
	hood.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.resource_name = "cloak_hood_linen"
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	hood.surface_set_material(0, material)
	return hood


## Hood down: the shell lies on the upper back as a flat, rounded pouch,
## its opening pressed against the back (so out of sight), over the cape.
static func _lowered(data: ClothCloakData, neck: Vector3, scale: float) -> PackedVector3Array:
	var opening := deg_to_rad(data.hood_opening_degrees)
	var length := 0.27 * scale
	var width := 0.12 * scale
	var depth := 0.04 * scale
	var back := neck.z - 0.155 * scale
	var points := PackedVector3Array()
	for row in DOWN:
		var v := float(row) / float(DOWN - 1)
		var round_off := sqrt(maxf(1.0 - v * v, 0.0)) * 0.9 + 0.1
		var y := neck.y + 0.03 * scale - v * length
		for column in AROUND:
			var azimuth := lerpf(-PI + opening, PI - opening, float(column) / float(AROUND - 1))
			points.append(Vector3(
				sin(azimuth) * width * round_off,
				y,
				back - depth * round_off * (1.0 + cos(azimuth)) * 0.5 - 0.01 * scale
			))
	return points


## Hood down, the mantle starts from a ring round the base of the neck.
static func _neck_ring(data: ClothCloakData, on_skeleton: Skeleton3D) -> PackedVector3Array:
	var neck := _rest(on_skeleton, &"Neck")
	var scale := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT
	var opening := deg_to_rad(data.hood_opening_degrees)
	var ring := PackedVector3Array()
	for column in AROUND:
		var azimuth := lerpf(-PI + opening, PI - opening, float(column) / float(AROUND - 1))
		ring.append(neck + Vector3(
			sin(azimuth) * 0.085 * scale, 0.02 * scale, -cos(azimuth) * 0.095 * scale + 0.005
		))
	return ring


static func _rest(on_skeleton: Skeleton3D, bone: StringName) -> Vector3:
	var index := on_skeleton.find_bone(bone)
	return on_skeleton.get_bone_global_rest(index).origin if index != -1 else Vector3.ZERO
