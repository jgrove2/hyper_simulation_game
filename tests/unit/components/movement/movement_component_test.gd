extends GdUnitTestSuite
## MovementComponent: camera-relative movement, acceleration and exhaustion.

var _movement: MovementComponent
var _stamina: StaminaComponent


func before_test() -> void:
	_stamina = StaminaComponent.new()
	add_child(_stamina)
	_stamina.set_physics_process(false)
	_movement = MovementComponent.new()
	_movement.stamina = _stamina
	_movement.walk_speed = 4.0
	_movement.acceleration_time = 0.1
	add_child(_movement)


func after_test() -> void:
	_movement.free()
	_stamina.free()


func test_up_input_moves_north_with_default_camera() -> void:
	var dir := MovementComponent.input_to_world(Vector2.UP, 0.0)
	assert_vector(dir).is_equal_approx(Vector3.FORWARD, Vector3.ONE * 0.001)


func test_input_is_relative_to_camera_yaw() -> void:
	# Camera turned +90 degrees looks west, so "up" walks west.
	var dir := MovementComponent.input_to_world(Vector2.UP, PI / 2.0)
	assert_vector(dir).is_equal_approx(Vector3.LEFT, Vector3.ONE * 0.001)


func test_diagonal_input_is_not_faster() -> void:
	var dir := MovementComponent.input_to_world(Vector2(1, -1), 0.0)
	assert_float(dir.length()).is_equal_approx(1.0, 0.001)


func test_analog_input_keeps_magnitude() -> void:
	assert_float(MovementComponent.input_to_world(Vector2(0.5, 0), 0.0).length()).is_equal_approx(
		0.5, 0.001
	)


func test_accelerates_to_full_speed() -> void:
	var v := _movement.compute_velocity(Vector3.ZERO, Vector2.RIGHT, 0.0, 0.05)
	assert_float(v.length()).is_equal_approx(2.0, 0.001)
	v = _movement.compute_velocity(v, Vector2.RIGHT, 0.0, 0.05)
	assert_float(v.length()).is_equal_approx(4.0, 0.001)
	v = _movement.compute_velocity(v, Vector2.RIGHT, 0.0, 0.05)
	assert_float(v.length()).is_equal_approx(4.0, 0.001)


func test_decelerates_to_stop() -> void:
	var v := _movement.compute_velocity(Vector3(4, 0, 0), Vector2.ZERO, 0.0, 0.1)
	assert_vector(v).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.001)


func test_exhaustion_slows_movement() -> void:
	_stamina.try_spend(_stamina.max_stamina)
	assert_float(_movement.get_max_speed()).is_equal_approx(
		4.0 * _stamina.exhausted_move_multiplier, 0.001
	)


func test_moving_signals() -> void:
	var events: Array[String] = []
	_movement.started_moving.connect(func() -> void: events.append("start"))
	_movement.stopped_moving.connect(func() -> void: events.append("stop"))
	_movement.move(Vector2.RIGHT, 0.0, 0.016)
	_movement.move(Vector2.RIGHT, 0.0, 0.016)
	_movement.move(Vector2.ZERO, 0.0, 0.016)
	assert_array(events).contains_exactly(["start", "stop"])
	assert_vector(_movement.move_direction).is_equal(Vector3.RIGHT)


func test_push_carries_the_body_and_dies_away() -> void:
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	body.add_child(shape)
	add_child(body)
	_movement.body = body
	_movement.push(Vector3(3.0, 5.0, 0.0))
	assert_vector(_movement.knockback_velocity).is_equal(Vector3(3.0, 0.0, 0.0))
	# move_and_slide steps by the frame's own delta outside physics, so
	# add up the shove each step hands it instead of reading the position.
	var travelled := 0.0
	for i in 600:
		travelled += _movement.knockback_velocity.x / 600.0
		_movement.move(Vector2.ZERO, 0.0, 1.0 / 600.0)
	assert_float(travelled).is_equal_approx(_movement.get_knockback_distance(3.0), 0.01)
	assert_vector(_movement.knockback_velocity).is_equal(Vector3.ZERO)
	# The walking underneath kept its own pace: nothing left over.
	assert_float(Vector3(body.velocity.x, 0, body.velocity.z).length()).is_less(0.01)
	body.free()
