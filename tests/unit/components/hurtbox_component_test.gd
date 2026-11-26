extends GdUnitTestSuite

var _health: HealthComponent
var _effects: StatusEffectComponent
var _hurtbox: HurtboxComponent


func before_test() -> void:
	_health = HealthComponent.new()
	_health.injury_ratio = 0.0
	_effects = StatusEffectComponent.new()
	_effects.health = _health
	_hurtbox = HurtboxComponent.new()
	_hurtbox.health = _health
	_hurtbox.status_effects = _effects
	add_child(_health)
	add_child(_effects)
	add_child(_hurtbox)
	_effects.set_physics_process(false)


func after_test() -> void:
	_hurtbox.free()
	_effects.free()
	_health.free()


func _hit(amount: float) -> HitData:
	var hit := HitData.new()
	hit.amount = amount
	return hit


func test_hit_damages_health() -> void:
	assert_float(_hurtbox.receive_hit(_hit(20.0))).is_equal(20.0)
	assert_float(_health.current_health).is_equal(80.0)


func test_armor_is_applied() -> void:
	_hurtbox.armor = 5.0
	_hurtbox.receive_hit(_hit(20.0))
	assert_float(_health.current_health).is_equal(85.0)


func test_status_effects_are_applied() -> void:
	var hit := _hit(1.0)
	hit.status_effects.append(BleedEffectData.new())
	_hurtbox.receive_hit(hit)
	assert_bool(_effects.has_effect(&"bleed")).is_true()


func test_stun_signal() -> void:
	var stuns: Array[float] = []
	_hurtbox.stunned.connect(func(d: float) -> void: stuns.append(d))
	var hit := _hit(1.0)
	_hurtbox.receive_hit(hit)
	hit.stun_duration = 0.4
	_hurtbox.receive_hit(hit)
	assert_array(stuns).contains_exactly([0.4])


func test_knockback_signal() -> void:
	var pushes: Array[float] = []
	_hurtbox.knocked_back.connect(func(s: float, _src: Node) -> void: pushes.append(s))
	var hit := _hit(1.0)
	hit.knockback = 2.5
	_hurtbox.receive_hit(hit)
	assert_array(pushes).contains_exactly([2.5])


func test_dead_target_ignores_hits() -> void:
	_health.take_damage(100.0)
	var received := [0]
	_hurtbox.hit_received.connect(func(_h: HitData, _d: float) -> void: received[0] += 1)
	assert_float(_hurtbox.receive_hit(_hit(10.0))).is_equal(0.0)
	assert_int(received[0]).is_equal(0)
