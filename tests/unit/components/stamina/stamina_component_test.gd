extends GdUnitTestSuite
## StaminaComponent: spending, draining, exhaustion and regeneration.

var _stamina: StaminaComponent


func before_test() -> void:
	_stamina = StaminaComponent.new()
	_stamina.max_stamina = 100.0
	_stamina.regen_per_second = 10.0
	_stamina.regen_delay = 1.0
	_stamina.recover_threshold = 0.25
	add_child(_stamina)
	_stamina.set_physics_process(false)  # drive time manually with tick()


func after_test() -> void:
	_stamina.free()


func test_starts_full() -> void:
	assert_float(_stamina.current_stamina).is_equal(100.0)
	assert_bool(_stamina.is_exhausted()).is_false()


func test_try_spend_succeeds_when_affordable() -> void:
	assert_bool(_stamina.try_spend(30.0)).is_true()
	assert_float(_stamina.current_stamina).is_equal(70.0)


func test_try_spend_fails_without_enough_stamina() -> void:
	_stamina.try_spend(80.0)
	assert_bool(_stamina.try_spend(30.0)).is_false()
	assert_float(_stamina.current_stamina).is_equal(20.0)


func test_spending_to_zero_exhausts() -> void:
	var events := [0]
	_stamina.exhausted.connect(func() -> void: events[0] += 1)
	_stamina.try_spend(100.0)
	assert_bool(_stamina.is_exhausted()).is_true()
	assert_int(events[0]).is_equal(1)


func test_cannot_spend_while_exhausted() -> void:
	_stamina.try_spend(100.0)
	_stamina.restore(10.0)  # below recover threshold
	assert_bool(_stamina.try_spend(5.0)).is_false()


func test_drain_returns_uncovered_amount() -> void:
	_stamina.try_spend(90.0)
	var overflow := _stamina.drain(25.0)
	assert_float(overflow).is_equal(15.0)
	assert_float(_stamina.current_stamina).is_equal(0.0)
	assert_bool(_stamina.is_exhausted()).is_true()


func test_drain_fully_covered_returns_zero() -> void:
	assert_float(_stamina.drain(40.0)).is_equal(0.0)
	assert_float(_stamina.current_stamina).is_equal(60.0)


func test_regen_waits_for_delay() -> void:
	_stamina.try_spend(50.0)
	_stamina.tick(0.5)
	assert_float(_stamina.current_stamina).is_equal(50.0)
	_stamina.tick(0.5)  # delay finished
	_stamina.tick(1.0)
	assert_float(_stamina.current_stamina).is_equal_approx(60.0, 0.001)


func test_regen_multiplier_speeds_up_regen() -> void:
	_stamina.regen_delay = 0.0
	_stamina.try_spend(50.0)
	_stamina.regen_multiplier = 2.0
	_stamina.tick(1.0)
	assert_float(_stamina.current_stamina).is_equal_approx(70.0, 0.001)


func test_regen_never_exceeds_max() -> void:
	_stamina.regen_delay = 0.0
	_stamina.try_spend(5.0)
	_stamina.tick(10.0)
	assert_float(_stamina.current_stamina).is_equal(100.0)


func test_recovers_after_threshold() -> void:
	var recovered := [0]
	_stamina.recovered.connect(func() -> void: recovered[0] += 1)
	_stamina.regen_delay = 0.0
	_stamina.try_spend(100.0)
	_stamina.tick(2.0)  # 20 stamina, still below 25
	assert_bool(_stamina.is_exhausted()).is_true()
	_stamina.tick(1.0)  # 30 stamina
	assert_bool(_stamina.is_exhausted()).is_false()
	assert_int(recovered[0]).is_equal(1)


func test_exhausted_multipliers() -> void:
	assert_float(_stamina.get_move_multiplier()).is_equal(1.0)
	assert_float(_stamina.get_damage_multiplier()).is_equal(1.0)
	_stamina.try_spend(100.0)
	assert_float(_stamina.get_move_multiplier()).is_equal(_stamina.exhausted_move_multiplier)
	assert_float(_stamina.get_attack_speed_multiplier()).is_equal(
		_stamina.exhausted_attack_speed_multiplier
	)
	assert_float(_stamina.get_damage_multiplier()).is_equal(_stamina.exhausted_damage_multiplier)


func test_reset_clears_exhaustion() -> void:
	_stamina.try_spend(100.0)
	_stamina.reset()
	assert_float(_stamina.current_stamina).is_equal(100.0)
	assert_bool(_stamina.is_exhausted()).is_false()
