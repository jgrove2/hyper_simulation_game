extends GdUnitTestSuite
## HitPause: the latest pause's own timer puts the game speed back, however
## early or late it fires; an older pause's timer never does.


func before_test() -> void:
	HitPause.enabled = true


func after_test() -> void:
	HitPause._until_msec = 0
	Engine.time_scale = 1.0


func test_its_own_timer_ends_the_pause_even_when_it_fires_early() -> void:
	HitPause.trigger(get_tree(), 10.0)
	assert_float(Engine.time_scale).is_equal(HitPause.SCALE)
	# Stands in for the timer firing before the msec clock reaches the end.
	HitPause._end(HitPause._pause_id)
	assert_bool(HitPause.is_active()).is_false()
	assert_float(Engine.time_scale).is_equal(1.0)


func test_a_longer_pause_outlives_the_shorter_ones_timer() -> void:
	HitPause.trigger(get_tree(), 5.0)
	var first := HitPause._pause_id
	HitPause.trigger(get_tree(), 10.0)
	HitPause._end(first)
	assert_bool(HitPause.is_active()).is_true()
	assert_float(Engine.time_scale).is_equal(HitPause.SCALE)
	HitPause._end(HitPause._pause_id)
	assert_float(Engine.time_scale).is_equal(1.0)
