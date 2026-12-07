class_name ClothHood
extends RefCounted
## The hood of a cloth cape (ClothCloakData.hood): a leather hood round the
## head, open at the face, over a mantle of three layered leather tiers on
## the shoulders, closed at the throat by a buckle, with rivets on the
## shoulders ([method create_clasp]). The cape hangs from under the mantle
## at the back ([method cape_anchor]), so the tiers hide where it is fixed.
## Built in code from the skeleton's rest pose like ClothCloak, so it fits
## every body, and skinned to it:
## - the shell follows the Head bone above the neck, so the head turns
##   inside it without poking out; its crown flops back a little;
## - the tiers ride on the upper chest, their outer parts partly on the
##   collarbones, so they shrug with the shoulders;
## - hood down (not on the linen cloak, whose hood is always up), the shell
##   lies flat on the upper back as a rounded pouch.
## It is not simulated: ClothingVisualComponent puts it on every model copy
## like any skinned garment, and swaps it when the hood goes up or down.

## Skin binds, in this order (ARRAY_BONES indices).
const BONES: Array[StringName] = [&"Head", &"UpperChest", &"LeftShoulder", &"RightShoulder"]
## Points round the head (face opening excluded) and from crown to neck.
const AROUND := 17
const DOWN := 9
## The lowest row of the shell, in degrees below the skull's middle.
const LOWEST_DEGREES := -38.0
## The mantle's tiers, top first, and the points round each one (a narrow
## split at the front, where the buckle is).
const TIERS := 3
const MANTLE_AROUND := 25
const MANTLE_SPLIT := 0.012
## Rows down each tier, as a share of the way from its top to its edge;
## past 1 is the turned-under lip that gives the leather its thickness.
const TIER_LEVELS: Array[float] = [0.0, 0.5, 0.97, 1.0, 1.2]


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


## The hood shell's points in [param on_skeleton]'s rest space, crown row first:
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
		# The first row is the very top of the crown (90 degrees): its points
		# meet in a line, so the shell is closed there.
		var elevation := lerpf(PI * 0.5, lowest, float(row) / float(DOWN - 1))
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


## A point on mantle tier [param tier] (0 = the top one round the neck),
## [param level] of the way from its top (0) to its edge (1; a little past
## is the lip turned under), [param azimuth] radians round from the middle
## of the back (+ towards the body's left). Each tier starts under the one
## above and reaches further out and down over the shoulders, and sags a
## little at the front.
static func mantle_point(
	data: ClothCloakData, on_skeleton: Skeleton3D, tier: int, level: float, azimuth: float
) -> Vector3:
	var neck := _rest(on_skeleton, &"Neck")
	var left_arm := _rest(on_skeleton, &"LeftUpperArm")
	var right_arm := _rest(on_skeleton, &"RightUpperArm")
	var scale := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT
	var shoulder_y := lerpf((left_arm.y + right_arm.y) * 0.5, neck.y, 0.7)
	var shoulder_x := absf(left_arm.x - right_arm.x) * 0.5
	var reach := data.mantle_reach * scale
	var front := maxf(0.0, -cos(azimuth))
	# Each tier runs from a top point to an edge point; tier 0 starts just
	# outside the hood's neck ring, the others under the tier above.
	var top: Vector3
	var edge_y: float
	var edge: Vector2
	match tier:
		0:
			var ring := neck_ring_point(data, on_skeleton, azimuth)
			var centre := (neck_ring_point(data, on_skeleton, 0.0) + neck_ring_point(data, on_skeleton, PI)) * 0.5
			top = centre + (ring - centre) * 1.1 - Vector3(0.0, 0.006 * scale, 0.0)
			edge_y = shoulder_y + 0.05 * scale
			edge = Vector2(shoulder_x * 0.78 + reach * 0.3, 0.135 * scale + 0.03 * scale * front)
		1:
			top = _ellipse(azimuth, neck.z, Vector2(shoulder_x * 0.6, 0.115 * scale), shoulder_y + 0.075 * scale)
			edge_y = shoulder_y - 0.008 * scale
			edge = Vector2(shoulder_x + 0.03 * scale + reach * 0.6, 0.165 * scale + 0.02 * scale * front)
		_:
			top = _ellipse(azimuth, neck.z, Vector2(shoulder_x * 0.85, 0.14 * scale), shoulder_y + 0.04 * scale)
			edge_y = shoulder_y - 0.055 * scale
			edge = Vector2(shoulder_x + 0.085 * scale + reach, 0.195 * scale + 0.01 * scale * front)
	var bottom := _ellipse(azimuth, neck.z, edge, edge_y - 0.03 * scale * front)
	var t := minf(level, 1.0)
	var point := top.lerp(bottom, t)
	# Domed a little between top and edge, out from the neck.
	var out := Vector3(point.x, 0.0, point.z - neck.z)
	point += out * 0.05 * sin(t * PI) + Vector3.UP * sin(t * PI) * 0.012 * scale
	if level > 1.0:
		# The lip: turned under, a little in and down from the edge.
		point -= out * (level - 1.0) * 0.25
		point.y -= (level - 1.0) * 0.1 * scale
	return point


static func _ellipse(azimuth: float, centre_z: float, radius: Vector2, y: float) -> Vector3:
	return Vector3(sin(azimuth) * radius.x, y, centre_z - cos(azimuth) * radius.y)


## Where the cape is fixed under the mantle, [param azimuth] radians round
## from the middle of the back: row 0 under the middle tier, row 1 just
## inside the bottom tier's edge, so both are out of sight.
static func cape_anchor(data: ClothCloakData, on_skeleton: Skeleton3D, row: int, azimuth: float) -> Vector3:
	var neck := _rest(on_skeleton, &"Neck")
	var point := (
		mantle_point(data, on_skeleton, 1, 0.6, azimuth)
		if row == 0
		else mantle_point(data, on_skeleton, 2, 0.9, azimuth)
	)
	var inward := 0.97 if row == 0 else 0.95
	return Vector3(point.x * inward, point.y, neck.z + (point.z - neck.z) * inward)


## The hood's mesh with the mantle: double-sided leather, skinned to
## [constant BONES].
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
		bones.append_array([0, 1, 2, 3])
		weights.append_array([head, 1.0 - head, 0.0, 0.0])
	var indices := PackedInt32Array()
	for row in DOWN - 1:
		for column in AROUND - 1:
			var a := row * AROUND + column
			var c := a + AROUND
			indices.append_array([a, a + 1, c, a + 1, c + 1, c])
	_add_mantle(data, on_skeleton, points, colors, bones, weights, indices)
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
	material.resource_name = "cloak_hood_leather"
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	hood.surface_set_material(0, material)
	return hood


## Appends the mantle's tiers to the hood mesh's arrays.
static func _add_mantle(
	data: ClothCloakData,
	on_skeleton: Skeleton3D,
	points: PackedVector3Array,
	colors: PackedColorArray,
	bones: PackedInt32Array,
	weights: PackedFloat32Array,
	indices: PackedInt32Array
) -> void:
	var left_arm := _rest(on_skeleton, &"LeftUpperArm")
	var shoulder_x := absf(left_arm.x)
	var rows := TIER_LEVELS.size()
	for tier in TIERS:
		var first := points.size()
		for level in TIER_LEVELS:
			# The last strip down to the edge is a darker band, the cut edge
			# of the leather, and so is the lip turned under.
			var color := data.mantle_edge_color if level >= 1.0 else data.mantle_color
			# Alternate shades, so the layers read apart.
			if level < 1.0:
				color = color.lightened(0.1) if tier == 1 else color.darkened(0.04 * tier)
			for column in MANTLE_AROUND:
				var azimuth := lerpf(
					-PI + MANTLE_SPLIT, PI - MANTLE_SPLIT, float(column) / float(MANTLE_AROUND - 1)
				)
				var point := mantle_point(data, on_skeleton, tier, level, azimuth)
				points.append(point)
				colors.append(color.srgb_to_linear())
				# Out over the shoulders it partly rides on the collarbone.
				var side := 0.5 * smoothstep(shoulder_x * 0.5, shoulder_x + 0.08, absf(point.x))
				bones.append_array([1, 2 if point.x > 0.0 else 3, 0, 0])
				weights.append_array([1.0 - side, side, 0.0, 0.0])
		for row in rows - 1:
			for column in MANTLE_AROUND - 1:
				var a := first + row * MANTLE_AROUND + column
				var c := a + MANTLE_AROUND
				indices.append_array([a, a + 1, c, a + 1, c + 1, c])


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


## The metalwork for [param on_skeleton]: a buckle closing the top tier at
## the throat on two short straps, and rivets on the tiers over the
## shoulders. A skinned MeshInstance3D riding on the upper chest; add it as
## a child of that skeleton.
static func create_clasp(data: ClothCloakData, on_skeleton: Skeleton3D) -> MeshInstance3D:
	var clasp := MeshInstance3D.new()
	clasp.name = "ClothClasp"
	clasp.mesh = build_clasp_mesh(data, on_skeleton)
	var skin := Skin.new()
	var chest := on_skeleton.find_bone(&"UpperChest")
	skin.add_named_bind(&"UpperChest", on_skeleton.get_bone_global_rest(chest).affine_inverse())
	clasp.skin = skin
	return clasp


## Where the buckle sits in rest space: the front of the top tier.
static func buckle_point(data: ClothCloakData, on_skeleton: Skeleton3D) -> Vector3:
	var scale := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT
	return mantle_point(data, on_skeleton, 0, 0.35, PI) + Vector3(0.0, 0.0, 0.008 * scale)


## The metalwork's mesh in rest space: a square buckle frame with its
## tongue, two leather straps into it, and rivet heads; vertex coloured,
## skinned to UpperChest.
static func build_clasp_mesh(data: ClothCloakData, on_skeleton: Skeleton3D) -> ArrayMesh:
	var scale := _rest(on_skeleton, &"Hips").y / ClothCloak.REFERENCE_HIP_HEIGHT
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := buckle_point(data, on_skeleton)
	var metal := data.metal_color
	var size := 0.04 * scale
	var bar := 0.007 * scale
	# The frame: four bars round a square, and the tongue across it.
	_box(surface, at + Vector3(0.0, size * 0.5, 0.0), Vector3.RIGHT, Vector3(size, bar, bar), metal)
	_box(surface, at - Vector3(0.0, size * 0.5, 0.0), Vector3.RIGHT, Vector3(size, bar, bar), metal)
	_box(surface, at + Vector3(size * 0.5, 0.0, 0.0), Vector3.UP, Vector3(size, bar, bar), metal)
	_box(surface, at - Vector3(size * 0.5, 0.0, 0.0), Vector3.UP, Vector3(size, bar, bar), metal)
	_box(surface, at + Vector3(0.0, 0.0, bar * 0.6), Vector3.RIGHT, Vector3(size * 1.1, bar * 0.6, bar * 0.6), metal)
	# The straps, either side into the frame.
	for side: float in [1.0, -1.0]:
		var from := mantle_point(data, on_skeleton, 0, 0.35, PI - side * 0.35)
		var to := at + Vector3(side * size * 0.3, 0.0, -0.002 * scale)
		_box(surface, (from + to) * 0.5 + Vector3(0.0, 0.0, 0.003 * scale), to - from,
			Vector3(from.distance_to(to), size * 0.7, 0.004 * scale), data.mantle_edge_color)
	# Rivets on the shoulders of the top two tiers.
	for tier in 2:
		for side: float in [1.0, -1.0]:
			var azimuth := side * deg_to_rad(88.0 if tier == 0 else 100.0)
			var stud := mantle_point(data, on_skeleton, tier, 0.78, azimuth)
			_box(surface, stud + Vector3(0.0, 0.004, 0.0) * scale, Vector3.RIGHT,
				Vector3(0.015, 0.015, 0.012) * scale, metal)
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
	material.resource_name = "cloak_buckle"
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.3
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


static func _rest(on_skeleton: Skeleton3D, bone: StringName) -> Vector3:
	var index := on_skeleton.find_bone(bone)
	return on_skeleton.get_bone_global_rest(index).origin if index != -1 else Vector3.ZERO
