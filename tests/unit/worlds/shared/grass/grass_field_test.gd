extends GdUnitTestSuite
## GrassField: the blade mesh, density map and clearing grass.

var _grass: GrassField


func before_test() -> void:
	_grass = GrassField.new()
	_grass.size = Vector2(10, 8)
	_grass.blades_per_square_metre = 2.0
	_grass.patchiness = 0.0
	add_child(_grass)


func after_test() -> void:
	_grass.free()


func test_one_quad_per_blade_with_corners_on_the_root() -> void:
	var arrays := _grass.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	assert_int(_grass.get_blade_count()).is_equal(160)
	assert_int(vertices.size()).is_equal(160 * 4)
	assert_int((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()).is_equal(160 * 6)
	for i in range(0, vertices.size(), 4):
		assert_vector(vertices[i + 1]).is_equal(vertices[i])
		assert_vector(vertices[i + 3]).is_equal(vertices[i])
		assert_float(vertices[i].y).is_equal(0.0)
		assert_bool(absf(vertices[i].x) <= 5.0 and absf(vertices[i].z) <= 4.0).is_true()
	assert_array(Array(uvs.slice(0, 4))).contains_exactly_in_any_order(
		[Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]
	)


func test_same_seed_same_mesh() -> void:
	var a: PackedVector3Array = _grass.build_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var b: PackedVector3Array = _grass.build_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_bool(a == b).is_true()


func test_bounds_cover_the_raised_blades() -> void:
	var box := _grass.custom_aabb
	assert_float(box.size.y).is_greater(_grass.blade_pixels.y * _grass.pixel_size * 2.0)
	assert_bool(box.has_point(Vector3(4.9, 0.3, -3.9))).is_true()


func test_density_has_six_levels() -> void:
	assert_float(GrassField.quantize_density(0.33)).is_equal_approx(0.4, 0.0001)
	assert_float(GrassField.quantize_density(0.05)).is_equal(0.0)
	assert_float(GrassField.quantize_density(1.2)).is_equal(1.0)
	assert_float(_grass.get_density_at(Vector3(1, 0, 1))).is_equal_approx(1.0, 0.01)


func test_patchiness_thins_but_keeps_levels() -> void:
	_grass.patchiness = 1.0
	var image := _grass.build_density_image()
	var found_lower := false
	for y in image.get_height():
		for x in image.get_width():
			var d := image.get_pixel(x, y).r * 5.0
			assert_float(absf(d - roundf(d))).is_less(0.02)
			found_lower = found_lower or d < 4.5
	assert_bool(found_lower).is_true()


func test_world_to_map_and_outside() -> void:
	assert_vector(Vector2(_grass.world_to_map(Vector3(-5, 0, -4)))).is_equal(Vector2(0, 0))
	assert_vector(Vector2(_grass.world_to_map(Vector3(0, 0, 0)))).is_equal(Vector2(10, 8))
	assert_float(_grass.get_density_at(Vector3(50, 0, 0))).is_equal(0.0)


func test_clear_area_removes_grass_under_footprint() -> void:
	_grass.clear_area(Vector3(2, 0, 2), Vector2(1, 1))
	assert_float(_grass.get_density_at(Vector3(2, 0, 2))).is_equal(0.0)
	assert_float(_grass.get_density_at(Vector3(-2, 0, -2))).is_greater(0.5)


func test_blockers_clear_grass() -> void:
	var crate := StaticBody3D.new()
	crate.add_to_group(&"grass_blocker")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 1, 1)
	shape.shape = box
	crate.add_child(shape)
	add_child(crate)
	crate.global_position = Vector3(-3, 0.5, 1)
	_grass.clear_under_blockers()
	assert_float(_grass.get_density_at(Vector3(-3, 0, 1))).is_equal(0.0)
	crate.free()


func test_trample_stamps_and_recovers() -> void:
	_grass.stamp_trample(Vector3(1, 0, 1))
	assert_float(_grass.get_trample_at(Vector3(1, 0, 1))).is_equal(1.0)
	assert_float(_grass.get_trample_at(Vector3(4, 0, 3))).is_equal(0.0)
	_grass.decay_trample(_grass.trample_recovery_time * 0.5)
	var half := _grass.get_trample_at(Vector3(1, 0, 1))
	assert_float(half).is_between(0.3, 0.7)
	_grass.decay_trample(_grass.trample_recovery_time)
	assert_float(_grass.get_trample_at(Vector3(1, 0, 1))).is_equal(0.0)


func test_tramplers_in_group_flatten_grass() -> void:
	var walker := Node3D.new()
	walker.add_to_group(&"grass_trampler")
	add_child(walker)
	walker.global_position = Vector3(-1, 0, 2)
	_grass._physics_process(_grass.trample_interval)
	assert_float(_grass.get_trample_at(Vector3(-1, 0, 2))).is_greater(0.9)
	walker.free()


func test_placeholder_atlas_has_variants() -> void:
	var tex := _grass.build_placeholder_atlas()
	assert_int(tex.get_width()).is_equal(_grass.blade_pixels.x * _grass.atlas_variants)
	assert_int(tex.get_height()).is_equal(_grass.blade_pixels.y)


func test_material_uses_grass_shader_and_pixel_grid() -> void:
	var material := _grass.material_override as ShaderMaterial
	assert_object(material).is_not_null()
	assert_float(material.get_shader_parameter(&"pixels_per_metre")).is_equal_approx(
		1.0 / _grass.pixel_size, 0.001
	)
	assert_int(_grass.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func test_stamp_trample_sector_only_in_front_within_radius() -> void:
	_grass.stamp_trample_sector(Vector3.ZERO, Vector3.FORWARD, 1.5, 90.0)
	assert_float(_grass.get_trample_at(Vector3(0, 0, -1.2))).is_greater(0.5)
	assert_float(_grass.get_trample_at(Vector3(0, 0, 1.2))).is_equal(0.0)
	assert_float(_grass.get_trample_at(Vector3(1.2, 0, 0.0))).is_equal(0.0)
	assert_float(_grass.get_trample_at(Vector3(0, 0, -3.0))).is_equal(0.0)


func test_grass_field_joins_its_group() -> void:
	assert_bool(_grass.is_in_group(&"grass_field")).is_true()
