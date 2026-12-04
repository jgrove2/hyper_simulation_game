extends GdUnitTestSuite
## EntityController and PlayerController: overrides, camera yaw and when the player turns with the camera.

const CAMERA_RIG := preload("res://entities/camera/camera_rig.tscn")


func test_base_controller_stands_still() -> void:
	var brain := auto_free(EntityController.new()) as EntityController
	assert_vector(brain.get_move_input()).is_equal(Vector2.ZERO)


func test_override_wins() -> void:
	var brain := auto_free(PlayerController.new()) as PlayerController
	brain.move_override = Vector2(0.5, -0.5)
	assert_vector(brain.get_move_input()).is_equal(Vector2(0.5, -0.5))


func test_player_controller_uses_rig_yaw() -> void:
	var rig := CAMERA_RIG.instantiate() as CameraRig
	rig.handle_input = false
	add_child(rig)
	var brain := PlayerController.new()
	brain.camera_rig = rig
	add_child(brain)
	rig.look(Vector2(90, 0))
	assert_float(brain.get_view_yaw()).is_equal_approx(-PI / 2.0, 0.001)
	brain.free()
	rig.free()


func test_base_controller_has_no_aim() -> void:
	var brain := auto_free(EntityController.new()) as EntityController
	assert_object(brain.get_aim()).is_null()


func test_aim_override_wins() -> void:
	var brain := auto_free(PlayerController.new()) as PlayerController
	brain.aim_override = Vector3.RIGHT
	assert_vector(brain.get_aim()).is_equal(Vector3.RIGHT)


func test_standing_at_ease_does_not_turn() -> void:
	var brain := PlayerController.new()
	add_child(brain)
	assert_bool(brain.is_in_combat()).is_false()
	assert_object(brain.get_aim()).is_null()
	brain.free()


func test_moving_aims_where_the_camera_looks() -> void:
	var rig := CAMERA_RIG.instantiate() as CameraRig
	rig.handle_input = false
	add_child(rig)
	var brain := PlayerController.new()
	brain.camera_rig = rig
	add_child(brain)
	# Walking backwards still faces the view.
	brain.move_override = Vector2.DOWN
	assert_vector(brain.get_aim()).is_equal_approx(Vector3.FORWARD, Vector3.ONE * 0.001)
	rig.look(Vector2(90, 0))
	assert_vector(brain.get_aim()).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.001)
	brain.free()
	rig.free()


func test_attack_or_block_aims_where_the_camera_looks() -> void:
	var brain := PlayerController.new()
	add_child(brain)
	for button: String in ["attack_override", "block_override"]:
		brain.set(button, true)
		assert_vector(brain.get_aim()).is_equal_approx(Vector3.FORWARD, Vector3.ONE * 0.001)
		brain.set(button, false)
		assert_object(brain.get_aim()).is_null()
	brain.free()
