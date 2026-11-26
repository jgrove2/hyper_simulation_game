extends GdUnitTestSuite

var _health: HealthComponent
var _effects: StatusEffectComponent
var _bleed: BleedEffectData


func before_test() -> void:
	_health = HealthComponent.new()
	_health.max_health = 100.0
	_health.injury_ratio = 0.0
	_effects = StatusEffectComponent.new()
	_effects.health = _health
	add_child(_health)
	add_child(_effects)
	_effects.set_physics_process(false)
	_bleed = BleedEffectData.new()
	_bleed.damage_per_second = 2.0
	_bleed.total_damage = 10.0


func after_test() -> void:
	_effects.free()
	_health.free()


func test_bleed_duration_from_stats() -> void:
	assert_float(_bleed.get_duration()).is_equal(5.0)


func test_apply_adds_effect() -> void:
	_effects.apply(_bleed)
	assert_bool(_effects.has_effect(&"bleed")).is_true()
	assert_int(_effects.get_stack_count(&"bleed")).is_equal(1)


func test_bleed_ticks_damage_over_time() -> void:
	_effects.apply(_bleed)
	_effects.tick(1.0)
	assert_float(_health.current_health).is_equal_approx(98.0, 0.001)


func test_bleed_wears_off_after_total_damage() -> void:
	var expired := [0]
	_effects.effect_expired.connect(func(_e: StatusEffect) -> void: expired[0] += 1)
	_effects.apply(_bleed)
	for i in 10:
		_effects.tick(1.0)
	assert_float(_health.current_health).is_equal_approx(90.0, 0.001)
	assert_bool(_effects.has_effect(&"bleed")).is_false()
	assert_int(expired[0]).is_equal(1)


func test_bleeds_stack() -> void:
	_effects.apply(_bleed)
	_effects.apply(_bleed)
	assert_int(_effects.get_stack_count(&"bleed")).is_equal(2)
	_effects.tick(1.0)
	assert_float(_health.current_health).is_equal_approx(96.0, 0.001)


func test_partial_resistance_reduces_bleed() -> void:
	_effects.resistances = {&"bleed": 0.5}
	_effects.apply(_bleed)
	for i in 10:
		_effects.tick(1.0)
	assert_float(_health.current_health).is_equal_approx(95.0, 0.001)


func test_full_resistance_blocks_effect() -> void:
	_effects.resistances = {&"bleed": 1.0}
	assert_object(_effects.apply(_bleed)).is_null()
	assert_bool(_effects.has_effect(&"bleed")).is_false()


func test_effects_clear_on_death() -> void:
	_effects.apply(_bleed)
	_health.take_damage(100.0)
	assert_bool(_effects.has_effect(&"bleed")).is_false()


func test_cannot_apply_to_dead_owner() -> void:
	_health.take_damage(100.0)
	assert_object(_effects.apply(_bleed)).is_null()


func test_apply_null_is_ignored() -> void:
	assert_object(_effects.apply(null)).is_null()
