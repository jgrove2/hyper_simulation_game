extends GdUnitTestSuite

const CAMERA_RIG := preload("res://entities/camera/camera_rig.tscn")


func test_base_controller_stands_still() -> void:
	var brain := auto_free(HumanController.new()) as HumanController
	assert_vector(brain.get_move_input()).is_equal(Vector2.ZERO)


func test_override_wins() -> void:
	var brain := auto_free(PlayerController.new()) as PlayerController
	brain.move_override = Vector2(0.5, -0.5)
	assert_vector(brain.get_move_input()).is_equal(Vector2(0.5, -0.5))


func test_player_controller_uses_rig_yaw() -> void:
	var rig := CAMERA_RIG.instantiate() as CameraRig
	rig.handle_input = false
	rig.rotate_duration = 0.0
	add_child(rig)
	var brain := PlayerController.new()
	brain.camera_rig = rig
	add_child(brain)
	rig.rotate_step(-1)
	assert_float(brain.get_view_yaw()).is_equal_approx(-PI / 2.0, 0.001)
	brain.free()
	rig.free()
