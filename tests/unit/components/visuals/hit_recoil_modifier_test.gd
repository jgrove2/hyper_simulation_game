extends GdUnitTestSuite
## HitRecoilModifier: the spring jolt of a blow, by direction and height.


func _peak(modifier: HitRecoilModifier, read: Callable) -> Vector2:
	var peak := Vector2.ZERO
	for i in 60:
		modifier.advance(1.0 / 60.0)
		var value: Vector2 = read.call()
		if value.length() > peak.length():
			peak = value
	return peak


func test_launch_speed_reaches_the_asked_peak() -> void:
	var modifier: HitRecoilModifier = auto_free(HitRecoilModifier.new())
	# A mid blow from the front (the push runs to the body's back, -Z).
	modifier.kick(Vector3(0, 0, -1), HitData.Height.MID, 1.0)
	var peak := _peak(modifier, modifier.get_spine_bend)
	var expected := deg_to_rad(HitRecoilModifier.SHAPES[HitData.Height.MID][0])
	assert_float(peak.x).is_equal_approx(-expected, expected * 0.1)
	assert_float(peak.y).is_equal_approx(0.0, 0.0001)


func test_high_blows_snap_the_head_low_ones_fold_the_spine() -> void:
	var high: HitRecoilModifier = auto_free(HitRecoilModifier.new())
	high.kick(Vector3(0, 0, -1), HitData.Height.HIGH, 1.0)
	var mid: HitRecoilModifier = auto_free(HitRecoilModifier.new())
	mid.kick(Vector3(0, 0, -1), HitData.Height.MID, 1.0)
	var low: HitRecoilModifier = auto_free(HitRecoilModifier.new())
	low.kick(Vector3(0, 0, -1), HitData.Height.LOW, 1.0)
	var high_head := _peak(high, high.get_head_bend)
	var mid_head := _peak(mid, mid.get_head_bend)
	assert_float(high_head.length()).is_greater(mid_head.length() * 2.0)
	# Struck low from the front, the body doubles over forward.
	assert_float(_peak(low, low.get_spine_bend).x).is_greater(0.0)


func test_side_blows_turn_the_shoulders_away() -> void:
	var modifier: HitRecoilModifier = auto_free(HitRecoilModifier.new())
	# Struck on the right: pushed to its left (+X), turns right (- yaw).
	modifier.kick(Vector3(1, 0, 0), HitData.Height.MID, 1.0)
	modifier.advance(0.05)
	assert_float(modifier.get_twist()).is_less(0.0)
	assert_float(modifier.get_spine_bend().y).is_less(0.0)


func test_settles_and_resets() -> void:
	var modifier: HitRecoilModifier = auto_free(HitRecoilModifier.new())
	modifier.kick(Vector3(0, 0, 1), HitData.Height.HIGH, 1.0)
	modifier.advance(0.1)
	assert_bool(modifier.is_resting()).is_false()
	modifier.advance(3.0)
	assert_bool(modifier.is_resting()).is_true()
	modifier.kick(Vector3(0, 0, 1), HitData.Height.HIGH, 1.0)
	modifier.advance(0.05)
	modifier.reset()
	assert_bool(modifier.is_resting()).is_true()


func test_no_kick_without_a_line() -> void:
	var modifier: HitRecoilModifier = auto_free(HitRecoilModifier.new())
	modifier.kick(Vector3.UP, HitData.Height.MID, 1.0)
	modifier.advance(0.05)
	assert_bool(modifier.is_resting()).is_true()
