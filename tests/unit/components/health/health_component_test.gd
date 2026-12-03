extends GdUnitTestSuite
## HealthComponent: damage, healing and dying once.

var _health: HealthComponent


func before_test() -> void:
	_health = HealthComponent.new()
	_health.max_health = 100.0
	_health.injury_ratio = 0.1
	_health.injury_threshold = 0.5
	_health.max_injury_ratio = 0.2
	add_child(_health)


func after_test() -> void:
	_health.free()


func test_starts_at_full_health() -> void:
	assert_float(_health.current_health).is_equal(100.0)
	assert_bool(_health.is_dead()).is_false()


func test_take_damage_reduces_health() -> void:
	var taken := _health.take_damage(30.0)
	assert_float(taken).is_equal(30.0)
	assert_float(_health.current_health).is_equal(70.0)


func test_damage_is_clamped_to_remaining_health() -> void:
	assert_float(_health.take_damage(250.0)).is_equal(100.0)
	assert_float(_health.current_health).is_equal(0.0)


func test_zero_or_negative_damage_does_nothing() -> void:
	assert_float(_health.take_damage(0.0)).is_equal(0.0)
	assert_float(_health.take_damage(-5.0)).is_equal(0.0)
	assert_float(_health.current_health).is_equal(100.0)


func test_died_emits_once() -> void:
	var deaths := [0]
	_health.died.connect(func() -> void: deaths[0] += 1)
	_health.take_damage(100.0)
	_health.take_damage(10.0)
	assert_int(deaths[0]).is_equal(1)
	assert_bool(_health.is_dead()).is_true()


func test_damage_taken_signal_reports_amount() -> void:
	var amounts: Array[float] = []
	_health.damage_taken.connect(func(amount: float) -> void: amounts.append(amount))
	_health.take_damage(25.0)
	assert_array(amounts).contains_exactly([25.0])


func test_heal_restores_health_up_to_max() -> void:
	_health.take_damage(20.0)
	assert_float(_health.heal(50.0)).is_equal(20.0)
	assert_float(_health.current_health).is_equal(100.0)


func test_cannot_heal_when_dead() -> void:
	_health.take_damage(100.0)
	assert_float(_health.heal(50.0)).is_equal(0.0)
	assert_bool(_health.is_dead()).is_true()


func test_no_lasting_injury_above_threshold() -> void:
	_health.take_damage(40.0)  # 60 left, above 50%
	assert_float(_health.lasting_injury).is_equal(0.0)


func test_lasting_injury_when_hit_below_threshold() -> void:
	_health.take_damage(60.0)  # 40 left, below 50%
	assert_float(_health.lasting_injury).is_equal_approx(6.0, 0.001)
	assert_float(_health.get_healable_max()).is_equal_approx(94.0, 0.001)


func test_heal_is_capped_by_lasting_injury() -> void:
	_health.take_damage(60.0)
	_health.heal(1000.0)
	assert_float(_health.current_health).is_equal_approx(94.0, 0.001)


func test_lasting_injury_is_capped() -> void:
	for i in 10:
		_health.take_damage(60.0)
		_health.heal(1000.0)
	assert_float(_health.lasting_injury).is_equal_approx(20.0, 0.001)


func test_cure_injury_restores_healable_max() -> void:
	_health.take_damage(60.0)
	_health.cure_injury()
	assert_float(_health.lasting_injury).is_equal(0.0)
	_health.heal(1000.0)
	assert_float(_health.current_health).is_equal(100.0)


func test_reset_restores_everything() -> void:
	_health.take_damage(100.0)
	_health.reset()
	assert_float(_health.current_health).is_equal(100.0)
	assert_bool(_health.is_dead()).is_false()
