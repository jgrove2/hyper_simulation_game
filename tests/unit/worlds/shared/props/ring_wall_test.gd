extends GdUnitTestSuite
## RingWall: boxes standing on a closed circle.


func test_boxes_close_the_circle() -> void:
	var wall: RingWall = auto_free(RingWall.new())
	wall.radius = 10.0
	wall.segments = 16
	wall.thickness = 1.0
	wall.height = 2.0
	add_child(wall)
	var boxes := wall.get_children()
	assert_int(boxes.size()).is_equal(16)
	for box: CollisionShape3D in boxes:
		var at := box.position * Vector3(1, 0, 1)
		assert_float(at.length()).is_equal_approx(10.5, 0.001)
		assert_float(box.position.y).is_equal_approx(1.0, 0.001)
		# Thick side faces outward.
		assert_vector(box.basis.z).is_equal_approx(at.normalized(), Vector3.ONE * 0.001)
		# Long enough to meet the next box at the outer face.
		assert_float((box.shape as BoxShape3D).size.x).is_greater(TAU * 11.0 / 16)


func test_rebuilding_does_not_double_the_boxes() -> void:
	var wall: RingWall = auto_free(RingWall.new())
	wall.segments = 8
	add_child(wall)
	wall.build()
	assert_int(wall.get_child_count()).is_equal(8)
