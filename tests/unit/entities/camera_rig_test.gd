extends GdUnitTestSuite

const CAMERA_RIG := preload("res://entities/camera/camera_rig.tscn")

var _rig: CameraRig
var _target: Node3D


func before_test() -> void:
	_target = Node3D.new()
	add_child(_target)
	_target.global_position = Vector3(3, 0, -2)
	_rig = CAMERA_RIG.instantiate()
	_rig.target = _target
	_rig.handle_input = false
	_rig.rotate_duration = 0.0
	add_child(_rig)


func after_test() -> void:
	_rig.free()
	_target.free()


func test_starts_on_target() -> void:
	assert_vector(_rig.global_position).is_equal_approx(Vector3(3, _rig.look_height, -2), Vector3.ONE * 0.001)


func test_rotate_steps_ninety_degrees() -> void:
	var steps: Array[int] = []
	_rig.rotated.connect(func(s: int) -> void: steps.append(s))
	_rig.rotate_step(1)
	assert_float(_rig.get_target_yaw()).is_equal_approx(PI / 2.0, 0.001)
	assert_float(_rig.rotation.y).is_equal_approx(PI / 2.0, 0.001)
	_rig.rotate_step(-1)
	_rig.rotate_step(-1)
	assert_float(_rig.get_target_yaw()).is_equal_approx(-PI / 2.0, 0.001)
	assert_array(steps).contains_exactly([1, 0, -1])


func test_zoom_is_clamped() -> void:
	_rig.zoom_by(-100.0)
	assert_float(_rig.target_zoom).is_equal(_rig.zoom_min)
	_rig.zoom_by(100.0)
	assert_float(_rig.target_zoom).is_equal(_rig.zoom_max)


func test_pitch_and_distance_applied() -> void:
	assert_float(_rig.pitch.rotation_degrees.x).is_equal_approx(-_rig.pitch_degrees, 0.01)
	assert_float(_rig.camera.position.z).is_equal_approx(_rig.zoom_distance, 0.001)


func test_follows_target_with_lag() -> void:
	_target.global_position = Vector3(10, 0, 0)
	_rig._process(0.05)
	var x := _rig.global_position.x
	assert_float(x).is_greater(3.0)
	assert_float(x).is_less(10.0)
