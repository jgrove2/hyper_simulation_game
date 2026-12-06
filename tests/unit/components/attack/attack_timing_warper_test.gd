extends GdUnitTestSuite
## AttackTimingWarper: anticipation, a 1-3 frame strike, weighted recovery.

const FRAME := 1.0 / 60.0


func _anim() -> AttackAnimation:
	var anim := AttackAnimation.new()
	anim.start_time = 0.1
	anim.strike_start_time = 0.22
	anim.contact_time = 0.3
	anim.end_time = 0.8
	anim.strike_frames = 2
	anim.anticipation_hold = 0.2
	anim.recovery_weight = 2.0
	return anim


func test_wind_up_ends_on_the_contact_frame() -> void:
	var anim := _anim()
	assert_float(AttackTimingWarper.windup_time(anim, 0.0, 0.24)).is_equal(anim.start_time)
	assert_float(AttackTimingWarper.windup_time(anim, 0.24, 0.24)).is_equal_approx(
		anim.contact_time, 0.0001
	)


func test_strike_is_crushed_into_its_frames() -> void:
	var anim := _anim()
	var windup := 0.24
	var lead := windup - 2.0 * FRAME
	# At the end of the anticipation the clip is at the strike start...
	assert_float(AttackTimingWarper.windup_time(anim, lead, windup)).is_equal_approx(
		anim.strike_start_time, 0.0001
	)
	# ...and two frames later at contact.
	assert_float(AttackTimingWarper.windup_time(anim, lead + 2.0 * FRAME, windup)).is_equal_approx(
		anim.contact_time, 0.0001
	)
	# Strike pace is far above the anticipation pace (explosive).
	var anticipation_speed := (anim.strike_start_time - anim.start_time) / lead
	var strike_speed := (anim.contact_time - anim.strike_start_time) / (2.0 * FRAME)
	assert_float(strike_speed).is_greater(anticipation_speed * 3.0)


func test_strike_frames_are_kept_between_one_and_three() -> void:
	var anim := _anim()
	anim.strike_frames = 1
	assert_float(AttackTimingWarper.strike_seconds(anim)).is_equal_approx(FRAME, 0.0001)
	anim.strike_frames = 3
	assert_float(AttackTimingWarper.strike_seconds(anim)).is_equal_approx(3.0 * FRAME, 0.0001)


func test_anticipation_holds_the_cocked_pose_before_the_strike() -> void:
	var anim := _anim()
	var windup := 0.24
	var lead := windup - 2.0 * FRAME
	var held_from := lead * (1.0 - anim.anticipation_hold)
	var a := AttackTimingWarper.windup_time(anim, held_from + 0.001, windup)
	var b := AttackTimingWarper.windup_time(anim, lead - 0.001, windup)
	assert_float(a).is_equal_approx(anim.strike_start_time, 0.0001)
	assert_float(b).is_equal_approx(anim.strike_start_time, 0.0001)


func test_unset_strike_start_is_two_thirds_to_contact() -> void:
	var anim := _anim()
	anim.strike_start_time = -1.0
	assert_float(AttackTimingWarper.get_strike_start(anim)).is_equal_approx(
		lerpf(anim.start_time, anim.contact_time, 2.0 / 3.0), 0.0001
	)


func test_recovery_is_quick_then_settles() -> void:
	var anim := _anim()
	var recovery := 0.4
	assert_float(AttackTimingWarper.recovery_time(anim, 0.0, recovery)).is_equal(anim.contact_time)
	assert_float(AttackTimingWarper.recovery_time(anim, recovery, recovery)).is_equal(anim.end_time)
	# The first half covers far more of the follow-through than the second.
	var half := AttackTimingWarper.recovery_time(anim, recovery * 0.5, recovery)
	var span := anim.end_time - anim.contact_time
	assert_float((half - anim.contact_time) / span).is_greater(0.7)


func test_speed_to_never_plays_backwards() -> void:
	assert_float(AttackTimingWarper.speed_to(0.5, 0.4, FRAME)).is_equal(0.0)
	assert_float(AttackTimingWarper.speed_to(0.4, 0.5, 0.1)).is_equal_approx(1.0, 0.0001)
