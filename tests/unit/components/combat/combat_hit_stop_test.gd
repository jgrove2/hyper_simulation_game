extends GdUnitTestSuite
## CombatHitStop: a freeze of one body's clock, counted in real time.

var _stop: CombatHitStop


func before_test() -> void:
	_stop = auto_free(CombatHitStop.new())


func test_idle_clock_runs_at_full_speed() -> void:
	assert_bool(_stop.is_active()).is_false()
	assert_float(_stop.get_time_scale()).is_equal(1.0)


func test_freeze_slows_the_clock_for_its_length_in_real_time() -> void:
	_stop.freeze(0.08, 0.03)
	assert_float(_stop.get_time_scale()).is_equal(0.03)
	# Real (unscaled) steps: 4 steps of 1/60 s = 0.067 s, still frozen.
	for i in 4:
		_stop.tick(1.0 / 60.0)
	assert_bool(_stop.is_active()).is_true()
	_stop.tick(1.0 / 60.0)
	assert_bool(_stop.is_active()).is_false()
	assert_float(_stop.get_time_scale()).is_equal(1.0)


func test_scale_and_length_are_clamped() -> void:
	_stop.freeze(1.0, 0.0)
	assert_float(_stop.time_left).is_equal(_stop.max_duration)
	assert_float(_stop.get_time_scale()).is_equal(_stop.min_scale)
	_stop.clear()
	_stop.freeze(0.05, 0.5)
	assert_float(_stop.get_time_scale()).is_equal(_stop.max_scale)


func test_a_second_freeze_only_lengthens() -> void:
	_stop.freeze(0.1)
	_stop.tick(0.05)
	_stop.freeze(0.02)
	assert_float(_stop.time_left).is_equal_approx(0.05, 0.0001)
	_stop.freeze(0.09)
	assert_float(_stop.time_left).is_equal_approx(0.09, 0.0001)


func test_signals_bracket_the_freeze() -> void:
	var events: Array[String] = []
	_stop.freeze_started.connect(func(_d: float, _s: float) -> void: events.append("start"))
	_stop.freeze_ended.connect(func() -> void: events.append("end"))
	_stop.freeze(0.06)
	_stop.freeze(0.07)
	_stop.tick(0.1)
	assert_array(events).is_equal(["start", "end"])


func test_disabled_does_nothing() -> void:
	_stop.enabled = false
	_stop.freeze(0.1)
	assert_bool(_stop.is_active()).is_false()


func test_exchange_freezes_both_sides_alike() -> void:
	var other: CombatHitStop = auto_free(CombatHitStop.new())
	CombatHitStop.exchange(_stop, other, 0.07, 0.04)
	for stop in [_stop, other]:
		assert_float(stop.time_left).is_equal_approx(0.07, 0.0001)
		assert_float(stop.get_time_scale()).is_equal(0.04)


func test_freeze_never_touches_the_global_clock() -> void:
	_stop.freeze(0.1)
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_bool(get_tree().paused).is_false()
