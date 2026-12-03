extends GdUnitTestSuite
## PixelModel on its own: capture setup, pixel grid, turning, toon materials.

const GLB := preload("res://assets/characters/void_creature/void_creature.glb")

var _facing: FacingComponent
var _model: PixelModel
var _camera: Camera3D


func before_test() -> void:
	_facing = FacingComponent.new()
	add_child(_facing)
	_camera = Camera3D.new()
	_camera.rotation = Vector3(-deg_to_rad(35.0), 0.0, 0.0)
	_camera.position = Vector3(0, 6, 8)
	add_child(_camera)
	_model = PixelModel.new()
	_model.facing = _facing
	_model.model_scene = GLB
	_model.camera_override = _camera
	add_child(_model)


func after_test() -> void:
	_model.free()
	_camera.free()
	_facing.free()


func test_capture_resolution_follows_pixel_size() -> void:
	_model.pixel_size = 0.06
	_model.capture_size = Vector2(2.4, 2.2)
	assert_vector(Vector2(_model.get_capture_pixels())).is_equal(Vector2(40, 37))
	assert_vector(Vector2(_model.get_capture_viewport().size)).is_equal(Vector2(40, 37))
	var quad := _model.get_display().mesh as QuadMesh
	assert_vector(quad.size).is_equal_approx(Vector2(40, 37) * 0.06, Vector2.ONE * 0.0001)
	_model.pixel_size = 0.03
	assert_vector(Vector2(_model.get_capture_viewport().size)).is_equal(Vector2(80, 74))


func test_capture_world_is_private() -> void:
	var capture := _model.get_capture_viewport()
	assert_bool(capture.own_world_3d).is_true()
	assert_bool(capture.transparent_bg).is_true()
	assert_object(_model.get_model()).is_not_null()
	assert_bool(capture.is_ancestor_of(_model.get_model())).is_true()


func test_shadow_copy_only_casts_shadows() -> void:
	var shadow := _model.get_node("ShadowPivot") as Node3D
	var meshes := shadow.find_children("*", "MeshInstance3D", true, false)
	assert_int(meshes.size()).is_equal(2)
	for mesh in meshes:
		assert_int((mesh as MeshInstance3D).cast_shadow).is_equal(
			GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		)
	assert_int(_model.get_display().cast_shadow).is_equal(
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)


func test_every_surface_gets_a_toon_material() -> void:
	# Body (skin, eyes) + shorts (leather, waistband).
	assert_int(_model.get_toon_materials().size()).is_equal(4)
	var glowing := 0
	for material in _model.get_toon_materials():
		var emission: Color = material.get_shader_parameter(&"emission")
		if emission.get_luminance() > 0.1:
			glowing += 1
	assert_int(glowing).is_equal(1)


func test_display_faces_the_camera_at_the_character() -> void:
	_model.global_position = Vector3(1.0, 0.0, -2.0)
	_model.refresh()
	var display := _model.get_display()
	assert_vector(display.global_basis.z).is_equal_approx(
		_camera.global_basis.z, Vector3.ONE * 0.001
	)
	var expected := Vector3(1.0, _model.capture_center_height, -2.0)
	assert_float(display.global_position.distance_to(expected)).is_less(_model.pixel_size)


func test_pixel_snap_lands_on_the_grid() -> void:
	var basis := _camera.global_basis
	for point in [Vector3(0.013, 0.7, 0.2), Vector3(-3.31, 0.8, 4.07), Vector3(10.5, 0.8, -7.77)]:
		var snapped: Vector3 = point + PixelModel.pixel_snap_offset(point, basis, 0.06)
		var x := snapped.dot(basis.x) / 0.06
		var y := snapped.dot(basis.y) / 0.06
		assert_float(x - roundf(x)).is_equal_approx(0.0, 0.0001)
		assert_float(y - roundf(y)).is_equal_approx(0.0, 0.0001)
		# Only moves within the camera plane.
		assert_float(PixelModel.pixel_snap_offset(point, basis, 0.06).dot(basis.z)).is_equal_approx(
			0.0, 0.0001
		)


func test_turns_towards_aim_at_turn_speed() -> void:
	_model.yaw = 0.0
	_facing.face_towards(Vector3.LEFT)
	_model.turn_speed = PI
	_model.update_turn(0.25)
	assert_float(_model.yaw).is_equal_approx(PI / 4.0, 0.0001)
	_model.update_turn(1.0)
	assert_vector(_model.get_forward()).is_equal_approx(Vector3.LEFT, Vector3.ONE * 0.0001)


func test_zero_turn_speed_snaps() -> void:
	_model.turn_speed = 0.0
	_facing.face_towards(Vector3(1, 0, 1))
	_model.update_turn(0.001)
	assert_vector(_model.get_forward()).is_equal_approx(
		Vector3(1, 0, 1).normalized(), Vector3.ONE * 0.0001
	)


func test_model_front_points_along_forward() -> void:
	# The glTF model faces +Z; the pivot adds PI so it faces get_forward().
	_facing.face_towards(Vector3.RIGHT)
	_model.turn_speed = 0.0
	_model._process(0.016)
	var pivot := _model.get_node("Capture/Pivot") as Node3D
	assert_vector(pivot.global_basis.z).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.001)


func test_states_without_clips() -> void:
	assert_bool(_model.has_state(&"walk")).is_false()
	assert_bool(_model.has_state(&"death")).is_true()
	_model.set_state(&"death")
	_model._process(1.0)
	assert_float(_model.get_death_progress()).is_equal(1.0)
	_model.set_state(&"idle")
	assert_float(_model.get_death_progress()).is_equal(0.0)


func test_light_falls_back_without_a_sun() -> void:
	_model._process(0.016)
	var direction: Vector3 = _model.get_toon_materials()[0].get_shader_parameter(&"light_direction")
	assert_vector(direction).is_equal_approx(
		_model.fallback_light_direction.normalized(), Vector3.ONE * 0.001
	)


func test_emission_strength_scales_only_glowing_surfaces() -> void:
	var before: Array[Color] = []
	for material in _model.get_toon_materials():
		before.append(material.get_shader_parameter(&"emission"))
	_model.emission_strength = 3.0
	var materials := _model.get_toon_materials()
	for i in materials.size():
		var after: Color = materials[i].get_shader_parameter(&"emission")
		assert_float(after.r).is_equal_approx(before[i].r * 3.0, 0.0001)
		assert_float(after.b).is_equal_approx(before[i].b * 3.0, 0.0001)


func test_clips_with_root_motion_are_made_in_place() -> void:
	# Jog Right was downloaded without "In Place": its hips travel sideways.
	var source := AnimationLibrary.new()
	source.add_animation(
		&"jog_right", load("res://assets/characters/void_creature/animations/jog_right.res")
	)
	var original := source.get_animation(&"jog_right")
	var clean := PixelModel._make_in_place(source).get_animation(&"jog_right")
	var track := clean.find_track(^"%GeneralSkeleton:Hips", Animation.TYPE_POSITION_3D)
	assert_int(track).is_greater_equal(0)
	var keys := clean.track_get_key_count(track)
	var first: Vector3 = clean.track_get_key_value(track, 0)
	var last: Vector3 = clean.track_get_key_value(track, keys - 1)
	assert_float(Vector2(last.x - first.x, last.z - first.z).length()).is_less(0.01)
	# The bob stays, and the source clip is untouched.
	var mid := keys / 2
	assert_float((clean.track_get_key_value(track, mid) as Vector3).y).is_equal(
		(original.track_get_key_value(track, mid) as Vector3).y
	)
	var original_last: Vector3 = original.track_get_key_value(track, keys - 1)
	assert_float(absf(original_last.x - first.x)).is_greater(0.5)


# --- Ragdoll ------------------------------------------------------------------


func test_ragdoll_mirrors_the_shadow_skeleton_onto_the_drawn_one() -> void:
	var shadow := _model.get_simulation_skeleton()
	var drawn := _model.get_capture_skeleton()
	assert_bool(_model.get_node("ShadowPivot").is_ancestor_of(shadow)).is_true()
	assert_object(drawn).is_not_same(shadow)
	_model.begin_ragdoll(shadow.find_bone("Hips"))
	var arm := shadow.find_bone("LeftUpperArm")
	var turn := Quaternion(Vector3.RIGHT, 0.7)
	shadow.set_bone_pose_rotation(arm, turn)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_float(drawn.get_bone_pose_rotation(arm).angle_to(turn)).is_equal_approx(0.0, 0.01)
	_model.end_ragdoll()
	(
		assert_float(
			drawn.get_bone_pose_rotation(arm).angle_to(
				drawn.get_bone_rest(arm).basis.get_rotation_quaternion()
			)
		)
		. is_equal_approx(0.0, 0.01)
	)


func test_capture_follows_the_ragdolls_hips() -> void:
	var shadow := _model.get_simulation_skeleton()
	var hips := shadow.find_bone("Hips")
	_model.begin_ragdoll(hips)
	shadow.set_bone_pose_position(hips, Vector3(0.5, 0.1, -3.0))
	await get_tree().process_frame
	await get_tree().process_frame
	var at := shadow.global_transform * Vector3(0.5, 0.1, -3.0)
	assert_vector(_model.get_ragdoll_focus()).is_equal_approx(at, Vector3.ONE * 0.001)
	assert_float(_model.get_display().global_position.distance_to(at)).is_less(_model.pixel_size)
	_model.end_ragdoll()
	var standing := _model.global_position + Vector3.UP * _model.capture_center_height
	assert_float(_model.get_display().global_position.distance_to(standing)).is_less(
		_model.pixel_size
	)


func test_capture_follows_a_body_tumbling_in_one_piece() -> void:
	_model.begin_ragdoll(-1)
	_model.set_ragdoll_motion(Transform3D(Basis.IDENTITY, Vector3(2, 0, 0)), Vector3(2, 0.3, 0))
	_model.refresh()
	assert_float(_model.get_display().global_position.distance_to(Vector3(2, 0.3, 0))).is_less(
		_model.pixel_size
	)
	for path in ["Capture/Pivot/Fall", "ShadowPivot/Fall"]:
		assert_vector((_model.get_node(path) as Node3D).global_position).is_equal_approx(
			Vector3(2, 0, 0), Vector3.ONE * 0.001
		)


func test_no_procedural_fall_while_ragdolling() -> void:
	_model.begin_ragdoll(_model.get_simulation_skeleton().find_bone("Hips"))
	_model.set_state(&"death")
	_model._process(1.0)
	var fall := _model.get_node("ShadowPivot/Fall") as Node3D
	assert_vector(fall.rotation).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.001)
