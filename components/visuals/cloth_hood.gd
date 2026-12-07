class_name ClothHood
extends RefCounted
## The hood of a cloth cape (ClothCloakData.hood): a linen shell round the
## head, open at the face, down to a ring round the neck. The cape is one
## sheet from that ring down (ClothCloak: its top rows lie over the
## shoulders out to [method mantle_edge]), so hood and cape read as one
## cloak. A cord tied between two leather tabs closes it at the throat
## ([method create_clasp]). Built in code from the skeleton's rest pose like
## ClothCloak, so it fits every body, and skinned to it:
## - hood up: the neck ring rides on the upper chest with the cape, and the
##   shell follows the Head bone above it, so the head turns inside it
##   without poking out; its crown is loose and flops back and down;
## - hood down: the shell lies flat on the upper back as a rounded pouch and
##   rides on the upper chest.
## It is not simulated: ClothingVisualComponent puts it on every model copy
## like any skinned garment, and swaps it when the hood goes up or down.

## Skin binds, in this order (ARRAY_BONES indices).
const BONES: Array[StringName] = [&"Head", &"UpperChest"]
## Points round the head (face opening excluded) and from crown to neck.
const AROUND := 17
const DOWN := 9
## The lowest row of the shell, in degrees below the skull's middle.
const LOWEST_DEGREES := -38.0
## Cord and leather tab colours of the clasp.
const CORD_COLOR := Color("6a4a30")
const TAB_COLOR := Color("5b3a22")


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
## [constant AROUND] across, [constant DOWN] rows.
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
	var lowest := deg_to_rad(LOWEST_DEGREES)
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
	return points


## A point on the hood's lowest ring, round the base of the neck,
## [param azimuth] radians round from the middle of the back (+ towards the
## body's left). The cape's top row lies on this ring.
static func neck_ring_point(data: ClothCloakData, on_skeleton: Skeleton3D, azimuth: float) -> Vector3:
	var head := _rest(on_skeleton, &"Head")
	var size := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT * data.hood_size
	var centre := head + Vector3(0.0, 0.045 * size, data.hood_reach * size)
	var radius := Vector3(0.12, 0.14, 0.135) * size
	var elevation := deg_to_rad(LOWEST_DEGREES)
	return centre + Vector3(
		radius.x * cos(elevation) * sin(azimuth),
		radius.y * sin(elevation),
		-radius.z * cos(elevation) * cos(azimuth)
	)


## Where the cape's shoulder part ends, [param azimuth] radians round from
## the middle of the back (+ towards the body's left): out past the
## shoulders, over a tunic's sleeves, and lower towards the front where the
## edges fall down the chest. ClothCloak pins its top rows from the neck ring
## out to here and lets the rest hang.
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


## The hood's mesh: double-sided linen, skinned to [constant BONES].
static func build_mesh(data: ClothCloakData, on_skeleton: Skeleton3D, up: bool) -> ArrayMesh:
	var points := rest_points(data, on_skeleton, up)
	var scale := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT
	# The neck ring rides on the upper chest with the cape's top; the shell
	# turns over to the head within a hand's width above it.
	var ring_y := neck_ring_point(data, on_skeleton, PI).y
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in points.size():
		colors.append(data.hood_color.srgb_to_linear())
		var head := 0.0
		if up:
			head = smoothstep(ring_y + 0.005 * scale, ring_y + 0.08 * scale, points[i].y)
		bones.append_array([0, 1, 0, 0])
		weights.append_array([head, 1.0 - head, 0.0, 0.0])
	var indices := PackedInt32Array()
	for row in DOWN - 1:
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


## The clasp at the throat for [param on_skeleton]: a leather tab on each
## front edge of the cloak and a cord tied between them, its ends hanging.
## A skinned MeshInstance3D riding on the upper chest; add it as a child of
## that skeleton.
static func create_clasp(data: ClothCloakData, on_skeleton: Skeleton3D) -> MeshInstance3D:
	var clasp := MeshInstance3D.new()
	clasp.name = "ClothClasp"
	clasp.mesh = build_clasp_mesh(data, on_skeleton)
	var skin := Skin.new()
	var chest := on_skeleton.find_bone(&"UpperChest")
	skin.add_named_bind(&"UpperChest", on_skeleton.get_bone_global_rest(chest).affine_inverse())
	clasp.skin = skin
	return clasp


## Where the clasp's tabs sit in rest space, [left, right]: on the cloak's
## front edges just under the neck ring, a little proud of the cloth.
static func clasp_points(data: ClothCloakData, on_skeleton: Skeleton3D) -> PackedVector3Array:
	var wrap := deg_to_rad(data.top_wrap_degrees)
	var scale := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT
	var points := PackedVector3Array()
	for side: float in [1.0, -1.0]:
		var ring := neck_ring_point(data, on_skeleton, wrap * side)
		var edge := mantle_edge(data, on_skeleton, wrap * side)
		points.append(ring.lerp(edge, 0.3) + Vector3(0.0, 0.0, 0.01 * scale))
	return points


## The clasp's mesh in rest space: two flat tabs and a sagging cord between
## them with two loose ends, vertex coloured, skinned to UpperChest.
static func build_clasp_mesh(data: ClothCloakData, on_skeleton: Skeleton3D) -> ArrayMesh:
	var scale := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT
	var ends := clasp_points(data, on_skeleton)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var knot := (ends[0] + ends[1]) * 0.5 + Vector3(0.0, -0.012, 0.012) * scale
	for side in 2:
		var inward := (knot - ends[side]).normalized()
		_box(surface, ends[side] + inward * 0.01 * scale, inward,
			Vector3(0.034, 0.02, 0.006) * scale, TAB_COLOR)
	# The cord: from tab to tab, sagging through the knot.
	var cord := PackedVector3Array()
	for i in 9:
		var t := float(i) / 8.0
		var point := ends[0].lerp(ends[1], t) + Vector3(0.0, 0.0, 0.006 * scale)
		point += (knot - (ends[0] + ends[1]) * 0.5) * sin(t * PI)
		cord.append(point)
	_tube(surface, cord, 0.0035 * scale, CORD_COLOR)
	# Two loose ends hanging from the knot, one a little longer.
	for side: float in [1.0, -1.0]:
		var strand := PackedVector3Array()
		for i in 5:
			var t := float(i) / 4.0
			strand.append(knot + Vector3(
				side * 0.01 * t, -t * (0.075 if side > 0.0 else 0.06), 0.005 * sin(t * PI)
			) * scale)
		_tube(surface, strand, 0.003 * scale, CORD_COLOR)
	surface.generate_normals()
	var arrays := surface.commit_to_arrays()
	var count := (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in count:
		bones.append_array([0, 0, 0, 0])
		weights.append_array([1.0, 0.0, 0.0, 0.0])
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var clasp := ArrayMesh.new()
	clasp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.resource_name = "cloak_clasp"
	material.vertex_color_use_as_albedo = true
	clasp.surface_set_material(0, material)
	return clasp


## A box of [param size] centred on [param at], long along [param along],
## its broad face looking forward (+Z).
static func _box(
	surface: SurfaceTool, at: Vector3, along: Vector3, size: Vector3, color: Color
) -> void:
	var x := along.normalized() * size.x * 0.5
	var z := Vector3.BACK.slide(along.normalized()).normalized() * size.z * 0.5
	var y := z.cross(x).normalized() * size.y * 0.5
	var corners: Array[Vector3] = []
	for k in 8:
		corners.append(
			at
			+ x * (1.0 if k & 1 else -1.0)
			+ y * (1.0 if k & 2 else -1.0)
			+ z * (1.0 if k & 4 else -1.0)
		)
	var faces := [[0, 1, 3, 2], [4, 6, 7, 5], [0, 4, 5, 1], [2, 3, 7, 6], [0, 2, 6, 4], [1, 5, 7, 3]]
	surface.set_color(color.srgb_to_linear())
	for face: Array in faces:
		for index: int in [0, 1, 2, 0, 2, 3]:
			surface.add_vertex(corners[face[index]])


## A six-sided tube of [param radius] along [param path].
static func _tube(surface: SurfaceTool, path: PackedVector3Array, radius: float, color: Color) -> void:
	surface.set_color(color.srgb_to_linear())
	var rings: Array[PackedVector3Array] = []
	for i in path.size():
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := tangent.cross(Vector3.BACK)
		if side.length() < 0.1:
			side = tangent.cross(Vector3.UP)
		side = side.normalized()
		var up := side.cross(tangent).normalized()
		var ring := PackedVector3Array()
		for k in 6:
			var angle := TAU * k / 6.0
			ring.append(path[i] + (side * cos(angle) + up * sin(angle)) * radius)
		rings.append(ring)
	for i in path.size() - 1:
		for k in 6:
			var a := rings[i][k]
			var b := rings[i][(k + 1) % 6]
			var c := rings[i + 1][k]
			var d := rings[i + 1][(k + 1) % 6]
			for corner: Vector3 in [a, c, b, b, c, d]:
				surface.add_vertex(corner)


static func _rest(on_skeleton: Skeleton3D, bone: StringName) -> Vector3:
	var index := on_skeleton.find_bone(bone)
	return on_skeleton.get_bone_global_rest(index).origin if index != -1 else Vector3.ZERO
