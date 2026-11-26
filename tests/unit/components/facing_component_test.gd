extends GdUnitTestSuite

const D := FacingComponent.Direction
const V := FacingComponent.View

var _facing: FacingComponent


func before_test() -> void:
	_facing = FacingComponent.new()
	add_child(_facing)


func after_test() -> void:
	_facing.free()


func test_direction_vectors() -> void:
	assert_vector(FacingComponent.direction_to_vector(D.NORTH)).is_equal_approx(Vector3.FORWARD, Vector3.ONE * 0.001)
	assert_vector(FacingComponent.direction_to_vector(D.WEST)).is_equal_approx(Vector3.LEFT, Vector3.ONE * 0.001)
	assert_vector(FacingComponent.direction_to_vector(D.SOUTH)).is_equal_approx(Vector3.BACK, Vector3.ONE * 0.001)
	assert_vector(FacingComponent.direction_to_vector(D.EAST)).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.001)


func test_snap_cardinals() -> void:
	assert_int(FacingComponent.snap(Vector3.FORWARD, D.SOUTH)).is_equal(D.NORTH)
	assert_int(FacingComponent.snap(Vector3.RIGHT, D.SOUTH)).is_equal(D.EAST)
	assert_int(FacingComponent.snap(Vector3(-1, 0, 0.3), D.NORTH)).is_equal(D.WEST)


func test_exact_diagonal_keeps_current_when_adjacent() -> void:
	var north_east := Vector3(1, 0, -1)
	assert_int(FacingComponent.snap(north_east, D.NORTH)).is_equal(D.NORTH)
	assert_int(FacingComponent.snap(north_east, D.EAST)).is_equal(D.EAST)


func test_face_towards_updates_and_signals() -> void:
	var changes: Array[int] = []
	_facing.facing_changed.connect(func(d: int) -> void: changes.append(d))
	_facing.face_towards(Vector3.LEFT)
	assert_int(_facing.facing).is_equal(D.WEST)
	assert_vector(_facing.aim_vector).is_equal(Vector3.LEFT)
	_facing.face_towards(Vector3.LEFT * 2.0)
	assert_array(changes).contains_exactly([D.WEST])


func test_zero_vector_keeps_facing() -> void:
	_facing.face_towards(Vector3.RIGHT)
	_facing.face_towards(Vector3.ZERO)
	assert_int(_facing.facing).is_equal(D.EAST)


func test_locked_facing_does_not_turn() -> void:
	_facing.locked = true
	_facing.face_towards(Vector3.FORWARD)
	assert_int(_facing.facing).is_equal(D.SOUTH)


func test_view_with_default_camera() -> void:
	# Camera yaw 0 looks north (-Z).
	assert_int(FacingComponent.view_from(D.NORTH, 0.0)).is_equal(V.BACK)
	assert_int(FacingComponent.view_from(D.SOUTH, 0.0)).is_equal(V.FRONT)
	assert_int(FacingComponent.view_from(D.WEST, 0.0)).is_equal(V.LEFT)
	assert_int(FacingComponent.view_from(D.EAST, 0.0)).is_equal(V.RIGHT)


func test_view_after_camera_rotation() -> void:
	# Camera turned +90 degrees looks west; north is now screen right.
	assert_int(FacingComponent.view_from(D.NORTH, PI / 2.0)).is_equal(V.RIGHT)
	assert_int(FacingComponent.view_from(D.WEST, PI / 2.0)).is_equal(V.BACK)
	assert_int(FacingComponent.view_from(D.NORTH, -PI / 2.0)).is_equal(V.LEFT)
	assert_int(FacingComponent.view_from(D.NORTH, PI)).is_equal(V.FRONT)


func test_view_names() -> void:
	_facing.facing = D.WEST
	assert_str(String(_facing.get_view_name(0.0))).is_equal("left")
