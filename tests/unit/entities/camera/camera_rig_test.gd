extends GdUnitTestSuite
## CameraRig: following with lag, free look, zoom, shoulder and walls.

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
	add_child(_rig)


func after_test() -> void:
	_rig.free()
	_target.free()


func test_starts_on_target() -> void:
	assert_vector(_rig.global_position).is_equal_approx(
		Vector3(3, _rig.look_height, -2), Vector3.ONE * 0.001
	)


func test_look_turns_and_tilts() -> void:
	var pitch_before := _rig.pitch_degrees
	_rig.look(Vector2(90, 10))
	assert_float(_rig.yaw).is_equal_approx(-PI / 2.0, 0.001)
	assert_float(_rig.rotation.y).is_equal_approx(-PI / 2.0, 0.001)
	assert_float(_rig.pitch_degrees).is_equal_approx(pitch_before + 10.0, 0.001)
	assert_vector(_rig.get_forward()).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.001)


func test_pitch_is_clamped() -> void:
	_rig.look(Vector2(0, 1000))
	assert_float(_rig.pitch_degrees).is_equal(_rig.pitch_max)
	_rig.look(Vector2(0, -1000))
	assert_float(_rig.pitch_degrees).is_equal(_rig.pitch_min)


func test_camera_sits_over_the_shoulder() -> void:
	assert_float(_rig.camera.position.x).is_equal_approx(_rig.shoulder_offset, 0.001)


func test_wall_pulls_the_camera_in() -> void:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(20, 20, 0.2)
	wall.add_child(shape)
	add_child(wall)
	wall.global_position = _rig.global_position + Vector3(0, 0, 2)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rig._process(0.0)
	assert_float(_rig.camera.global_position.z).is_less(wall.global_position.z)
	wall.free()
	_rig._process(0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_rig._process(0.0)
	assert_float(_rig.camera.position.z).is_equal_approx(_rig.zoom_distance, 0.001)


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


func test_hits_nearby_shake_the_camera_and_it_settles() -> void:
	assert_bool(_rig.is_in_group(&"camera_shake")).is_true()
	_rig.add_shake(0.5, _target.global_position)
	assert_float(_rig.trauma).is_equal_approx(0.5, 0.001)
	_rig._process(0.03)
	assert_vector(_rig.get_shake()).is_not_equal(Vector3.ZERO)
	for i in 60:
		_rig._process(1.0 / 60.0)
	assert_float(_rig.trauma).is_equal(0.0)
	assert_vector(_rig.get_shake()).is_equal(Vector3.ZERO)
	assert_float(_rig.camera.rotation.z).is_equal(0.0)


func test_far_hits_do_not_shake_and_it_can_be_off() -> void:
	_rig.add_shake(1.0, _target.global_position + Vector3(_rig.shake_far + 1.0, 0, 0))
	assert_float(_rig.trauma).is_equal(0.0)
	_rig.shake_enabled = false
	_rig.add_shake(1.0, _target.global_position)
	assert_float(_rig.trauma).is_equal(0.0)


## Sideways distance (metres, ground plane) of the camera from the line
## that runs from [param node] through the rig's target.
func _off_line(node: Node3D) -> float:
	var line := _target.global_position - node.global_position
	line.y = 0.0
	var cam := _rig.camera.global_position - _target.global_position
	cam.y = 0.0
	return absf(line.normalized().cross(cam).y)


## Whether the camera is on the far side of the player from [param node].
func _is_behind(node: Node3D) -> bool:
	var to := node.global_position - _target.global_position
	var cam := _rig.camera.global_position - _target.global_position
	to.y = 0.0
	cam.y = 0.0
	return to.dot(cam) < 0.0


func test_lock_target_swings_the_camera_behind_the_player() -> void:
	var enemy := Node3D.new()
	add_child(enemy)
	enemy.global_position = _target.global_position + Vector3(6, 0, 0)  # east
	var free_pitch := _rig.pitch_degrees
	var free_zoom := _rig.target_zoom
	_rig.lock_target = enemy
	for i in 60:
		_rig._process(1.0 / 60.0)
	# Looking east from behind the player, on the line from the enemy through
	# the player (give or take the shoulder), pulled back and levelled off.
	assert_float(absf(angle_difference(_rig.yaw, _rig.get_lock_yaw()))).is_less(0.01)
	assert_float(absf(angle_difference(_rig.yaw, -PI / 2.0))).is_less(0.1)
	assert_bool(_is_behind(enemy)).is_true()
	assert_float(_off_line(enemy)).is_less(1.4)
	assert_float(_rig.zoom_distance).is_equal_approx(_rig.lock_zoom_distance, 0.05)
	assert_float(_rig.pitch_degrees).is_equal_approx(_rig.lock_pitch_degrees, 0.2)
	# The player's own zoom is kept for later.
	assert_float(_rig.target_zoom).is_equal(free_zoom)
	# The enemy is in the picture.
	assert_bool(_rig.camera.is_position_in_frustum(enemy.global_position)).is_true()
	# Looking away holds for the grace time, then it swings back behind.
	_rig.look(Vector2(-90, 0))
	_rig._look_grace_left = _rig.lock_look_grace
	var looked := _rig.yaw
	_rig._process(1.0 / 60.0)
	assert_float(_rig.yaw).is_equal_approx(looked, 0.001)
	for i in 120:
		_rig._process(1.0 / 60.0)
	assert_float(absf(angle_difference(_rig.yaw, -PI / 2.0))).is_less(0.1)
	# The enemy walks round the player: the camera keeps behind.
	enemy.global_position = _target.global_position + Vector3(0, 0, 6)  # south
	for i in 60:
		_rig._process(1.0 / 60.0)
	assert_float(absf(angle_difference(_rig.yaw, PI))).is_less(0.1)
	assert_bool(_is_behind(enemy)).is_true()
	assert_bool(_rig.camera.is_position_in_frustum(enemy.global_position)).is_true()
	# Letting go eases the zoom and pitch back to the player's own.
	_rig.lock_target = null
	for i in 120:
		_rig._process(1.0 / 60.0)
	assert_float(_rig.zoom_distance).is_equal_approx(free_zoom, 0.05)
	assert_float(_rig.pitch_degrees).is_equal_approx(free_pitch, 0.1)
	enemy.free()


func test_a_close_target_swings_the_view_round_more_than_a_far_one() -> void:
	var enemy := Node3D.new()
	add_child(enemy)
	enemy.global_position = _target.global_position + Vector3(10, 0, 0)
	_rig.lock_target = enemy
	var far_swing := absf(angle_difference(_rig.get_lock_yaw(), -PI / 2.0))
	enemy.global_position = _target.global_position + Vector3(1.5, 0, 0)
	var near_swing := absf(angle_difference(_rig.get_lock_yaw(), -PI / 2.0))
	assert_float(far_swing).is_less(0.06)
	assert_float(near_swing).is_greater(far_swing * 3.0)
	assert_float(near_swing).is_less(0.4)
	_rig.lock_target = null
	enemy.free()


func test_a_new_lock_target_swings_at_once_even_mid_look() -> void:
	var enemy := Node3D.new()
	add_child(enemy)
	enemy.global_position = _target.global_position + Vector3(-6, 0, 0)  # west
	_rig._look_grace_left = _rig.lock_look_grace
	_rig.lock_target = enemy
	for i in 30:
		_rig._process(1.0 / 60.0)
	assert_float(absf(angle_difference(_rig.yaw, PI / 2.0))).is_less(0.1)
	_rig.lock_target = null
	enemy.free()


func test_zooming_out_past_the_lock_distance_still_works() -> void:
	var enemy := Node3D.new()
	add_child(enemy)
	enemy.global_position = _target.global_position + Vector3(6, 0, 0)
	_rig.lock_target = enemy
	_rig.zoom_by(_rig.zoom_max)
	assert_float(_rig.get_zoom_goal()).is_equal(_rig.zoom_max)
	_rig.lock_target = null
	enemy.free()
