extends GdUnitTestSuite
## GrassField placement, rendering bounds and localized trampling.

var _grass: GrassField


func before_test() -> void:
	_grass = GrassField.new()
	_grass.size = Vector2(10, 8)
	_grass.blades_per_square_metre = 2.0
	_grass.patchiness = 0.0
	add_child(_grass)


func after_test() -> void:
	_grass.free()


func _rendered_chunks() -> Array[MultiMeshInstance3D]:
	var chunks: Array[MultiMeshInstance3D] = []
	for child in _grass.get_children():
		if child is MultiMeshInstance3D:
			chunks.append(child)
	return chunks


func test_chunks_instance_the_same_blade_mesh() -> void:
	var chunks := _rendered_chunks()
	assert_int(chunks.size()).is_equal(2)
	assert_bool(chunks[0].multimesh.mesh == chunks[1].multimesh.mesh).is_true()
	var total := 0
	for chunk in chunks:
		var instances := chunk.multimesh
		total += instances.instance_count
		assert_float(chunk.custom_aabb.size.x).is_less(_grass.size.x)
	assert_int(total).is_equal(160)


func test_same_seed_same_placements() -> void:
	var a := _grass._get_placements(
		Vector2(-5, -4), Vector2(3, 4), Vector2i.ZERO, Vector2i(16, 16), Vector2i.ZERO
	)
	_grass.rebuild()
	var b := _grass._get_placements(
		Vector2(-5, -4), Vector2(3, 4), Vector2i.ZERO, Vector2i(16, 16), Vector2i.ZERO
	)
	assert_int(a.size()).is_equal(128)
	assert_bool(a == b).is_true()


func test_camera_replaces_distant_chunks_and_thins_the_outer_band() -> void:
	_grass.size = Vector2(160, 160)
	_grass.draw_distance = 20.0
	_grass.rebuild()
	_grass._update_visible_chunks(Vector3(-52, 2, 0))
	assert_int(_grass._chunks.size()).is_equal(GrassField.CHUNKS_PER_FRAME)
	_grass._update_visible_chunks(Vector3(-52, 2, 0), 64)
	var first: Array[Vector2i] = _grass._chunks.keys()
	assert_int(first.size()).is_between(4, 64)
	var has_thinned := false
	for chunk in _rendered_chunks():
		var instances := chunk.multimesh
		has_thinned = has_thinned or instances.visible_instance_count < instances.instance_count
	assert_bool(has_thinned).is_true()
	_grass._update_visible_chunks(Vector3(52, 2, 0), 64)
	assert_int(_grass._chunks.size()).is_between(4, 64)
	for key in first:
		assert_bool(_grass._chunks.has(key)).is_false()


func test_density_falls_from_full_to_far_then_fades_at_draw_distance() -> void:
	_grass.draw_distance = 48.0
	_grass.detail_distance = 16.0
	_grass.far_density = 0.35
	_grass.edge_fade = 0.2
	assert_float(_grass.density_at_distance(3.0)).is_equal(1.0)
	assert_float(_grass.density_at_distance(20.0)).is_equal_approx(0.35, 0.001)
	assert_float(_grass.density_at_distance(38.0)).is_equal_approx(0.35, 0.001)
	assert_float(_grass.density_at_distance(44.0)).is_between(0.01, 0.34)
	assert_float(_grass.density_at_distance(48.0)).is_equal(0.0)
	_grass.draw_distance = 0.0
	assert_float(_grass.density_at_distance(500.0)).is_equal(1.0)


func test_whole_field_within_draw_distance_builds_at_once() -> void:
	_grass.size = Vector2(40, 40)
	_grass.rebuild()
	assert_int(_grass._chunks.size()).is_equal(25)


func test_chunks_in_view_are_built_before_those_behind() -> void:
	_grass.size = Vector2(160, 160)
	_grass.rebuild()
	var camera := Camera3D.new()
	add_child(camera)
	# Over the field's centre, looking towards -Z.
	camera.global_transform = Transform3D(Basis.from_euler(Vector3(-0.4, 0, 0)), Vector3(0, 2, 0))
	_grass._update_visible_chunks(camera.global_position, 12, camera.get_frustum())
	for key: Vector2i in _grass._visited_chunks:
		assert_bool(_grass._chunk_in_frustum(key, camera.get_frustum())).is_true()
	assert_bool(_grass._chunk_in_frustum(Vector2i(10, 14), camera.get_frustum())).is_false()
	camera.free()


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


func test_blades_have_curved_geometry() -> void:
	var chunk := _rendered_chunks()[0]
	var instances := chunk.multimesh
	var arrays := instances.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_int(vertices.size()).is_equal(25)
	assert_float(vertices[4].y).is_greater(0.6)
	assert_float(vertices[4].y).is_greater(vertices[3].y)
	assert_float(Vector2(vertices[4].x, vertices[4].z).length()).is_greater(0.25)
	assert_int(chunk.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func test_empty_surface_omits_chunks_and_trample_updates() -> void:
	var surface := GrassSurface.new()
	surface.outline = PackedVector2Array([
		Vector2(-5, -4), Vector2(3, -4), Vector2(3, 4), Vector2(-5, 4)
	])
	_grass.surfaces = [surface]
	_grass.rebuild()
	assert_int(_rendered_chunks().size()).is_equal(1)
	var placements := _grass._get_placements(
		Vector2(-5, -4), Vector2(3, 4), Vector2i.ZERO, Vector2i(16, 16), Vector2i.ZERO
	)
	assert_int(placements.size()).is_equal(0)
	_grass.stamp_trample(Vector3.ZERO)
	assert_float(_grass.get_trample_at(Vector3.ZERO)).is_equal(0.0)
	assert_int(_grass._dirty_chunks.size()).is_equal(0)


func test_trampling_across_boundary_only_updates_touched_chunks() -> void:
	_grass.chunk_size = 4.0
	_grass.trample_radius = 0.8
	_grass.rebuild()
	_grass.stamp_trample(Vector3(-1.1, 0, -2.0))
	assert_float(_grass.get_trample_at(Vector3(-1.4, 0, -2.0))).is_equal(1.0)
	assert_float(_grass.get_trample_at(Vector3(-0.8, 0, -2.0))).is_equal(1.0)
	assert_int(_grass._dirty_chunks.size()).is_equal(2)
	_grass._physics_process(_grass.trample_recovery_time)
	assert_int(_grass._active_chunks.size()).is_equal(0)
	assert_int(_grass._dirty_chunks.size()).is_equal(0)
	assert_float(_grass.get_trample_at(Vector3(-0.8, 0, -2.0))).is_equal(0.0)


func test_stamp_trample_sector_only_in_front_within_radius() -> void:
	_grass.stamp_trample_sector(Vector3.ZERO, Vector3.FORWARD, 1.5, 90.0)
	assert_float(_grass.get_trample_at(Vector3(0, 0, -1.2))).is_greater(0.5)
	assert_float(_grass.get_trample_at(Vector3(0, 0, 1.2))).is_equal(0.0)
	assert_float(_grass.get_trample_at(Vector3(1.2, 0, 0.0))).is_equal(0.0)
	assert_float(_grass.get_trample_at(Vector3(0, 0, -3.0))).is_equal(0.0)


func test_grass_field_joins_its_group() -> void:
	assert_bool(_grass.is_in_group(&"grass_field")).is_true()
