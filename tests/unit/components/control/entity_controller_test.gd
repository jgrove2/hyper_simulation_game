extends GdUnitTestSuite
## EntityController and PlayerController: overrides, camera yaw and mouse or stick aim.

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
	rig.rotate_duration = 0.0
	add_child(rig)
	var brain := PlayerController.new()
	brain.camera_rig = rig
	add_child(brain)
	rig.rotate_step(-1)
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


func test_player_has_no_aim_until_a_device_is_used() -> void:
	var brain := PlayerController.new()
	add_child(brain)
	assert_int(brain.aim_device).is_equal(PlayerController.AimDevice.NONE)
	assert_object(brain.get_aim()).is_null()
	brain.free()


func test_mouse_motion_switches_to_mouse_aim() -> void:
	var brain := PlayerController.new()
	add_child(brain)
	brain._input(InputEventMouseMotion.new())
	assert_int(brain.aim_device).is_equal(PlayerController.AimDevice.MOUSE)
	brain.free()


func test_right_stick_aims_relative_to_camera() -> void:
	var rig := CAMERA_RIG.instantiate() as CameraRig
	rig.handle_input = false
	rig.rotate_duration = 0.0
	add_child(rig)
	var brain := PlayerController.new()
	brain.camera_rig = rig
	add_child(brain)
	Input.action_press(&"aim_right", 1.0)
	var aim: Vector3 = brain.get_aim()
	assert_int(brain.aim_device).is_equal(PlayerController.AimDevice.STICK)
	assert_vector(aim).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.001)
	rig.rotate_step(1)
	aim = brain.get_aim()
	# Camera turned 90 degrees left: stick right now points world north.
	assert_vector(aim).is_equal_approx(Vector3.FORWARD, Vector3.ONE * 0.001)
	Input.action_release(&"aim_right")
	brain.free()
	rig.free()


func test_weak_stick_is_ignored() -> void:
	var brain := PlayerController.new()
	add_child(brain)
	Input.action_press(&"aim_up", 0.1)
	assert_object(brain.get_aim()).is_null()
	Input.action_release(&"aim_up")
	brain.free()


func test_aim_from_screen_points_at_cursor_ground_point() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 10, 0)
	camera.rotation.x = -PI / 2.0
	var center := camera.get_viewport().get_visible_rect().size / 2.0
	var right := PlayerController.aim_from_screen(camera, center + Vector2(100, 0), Vector3.ZERO)
	assert_float(right.x).is_greater(0.1)
	assert_float(right.z).is_equal_approx(0.0, 0.001)
	assert_float(right.y).is_equal(0.0)
	var down := PlayerController.aim_from_screen(camera, center + Vector2(0, 100), Vector3.ZERO)
	assert_float(down.z).is_greater(0.1)
	camera.free()
