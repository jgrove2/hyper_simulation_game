extends GdUnitTestSuite
## StunComponent: longest stun wins, counts down, cleared by death; a stunned
## Creature ignores its controller.

const VOID := preload("res://entities/void_creature/void_creature.tscn")

var _health: HealthComponent
var _stun: StunComponent
var _started: Array[float] = []
var _ended: int = 0


func before_test() -> void:
	_health = auto_free(HealthComponent.new())
	add_child(_health)
	_stun = auto_free(StunComponent.new())
	_stun.health = _health
	add_child(_stun)
	_stun.set_physics_process(false)
	_started = []
	_ended = 0
	_stun.stun_started.connect(func(d: float) -> void: _started.append(d))
	_stun.stun_ended.connect(func() -> void: _ended += 1)


func test_stun_lasts_its_duration_then_ends() -> void:
	assert_bool(_stun.stun(0.5)).is_true()
	assert_bool(_stun.is_stunned()).is_true()
	assert_array(_started).contains_exactly([0.5])
	_stun.tick(0.4)
	assert_bool(_stun.is_stunned()).is_true()
	assert_int(_ended).is_equal(0)
	_stun.tick(0.11)
	assert_bool(_stun.is_stunned()).is_false()
	assert_int(_ended).is_equal(1)


func test_longer_stun_replaces_shorter_but_never_the_reverse() -> void:
	_stun.stun(0.5)
	_stun.tick(0.3)
	assert_bool(_stun.stun(1.0)).is_true()
	assert_float(_stun.time_left).is_equal_approx(1.0, 0.0001)
	assert_bool(_stun.stun(0.4)).is_false()
	assert_float(_stun.time_left).is_equal_approx(1.0, 0.0001)
	assert_array(_started).contains_exactly([0.5, 1.0])
	assert_int(_ended).is_equal(0)


func test_zero_stun_does_nothing() -> void:
	assert_bool(_stun.stun(0.0)).is_false()
	assert_bool(_stun.is_stunned()).is_false()
	assert_array(_started).is_empty()


func test_death_clears_the_stun_and_the_dead_are_not_stunned() -> void:
	_stun.stun(2.0)
	_health.take_damage(10000.0)
	assert_bool(_stun.is_stunned()).is_false()
	assert_int(_ended).is_equal(1)
	assert_bool(_stun.stun(1.0)).is_false()


func test_stunned_creature_ignores_move_aim_and_turning() -> void:
	var creature: VoidCreature = auto_free(VOID.instantiate())
	add_child(creature)
	creature.set_physics_process(false)
	creature.movement.gravity = 0.0
	var brain: EntityController = auto_free(EntityController.new())
	creature.add_child(brain)
	creature.controller = brain
	brain.move_override = Vector2.RIGHT
	brain.aim_override = Vector3.LEFT
	creature.stun.stun(1.0)
	var start := creature.global_position
	var aim := creature.facing.aim_vector
	for i in 30:
		creature._physics_process(1.0 / 60.0)
	assert_float(creature.global_position.distance_to(start)).is_less(0.001)
	assert_vector(creature.facing.aim_vector).is_equal(aim)
	creature.stun.clear()
	for i in 10:
		creature._physics_process(1.0 / 60.0)
	assert_float(creature.global_position.x).is_greater(start.x)
	assert_vector(creature.facing.aim_vector).is_equal_approx(Vector3.LEFT, Vector3.ONE * 0.001)


func test_heavy_hit_stun_reaches_the_stun_component() -> void:
	var creature: VoidCreature = auto_free(VOID.instantiate())
	add_child(creature)
	creature.set_physics_process(false)
	var hit := HitData.new()
	hit.amount = 1.0
	hit.stun_duration = 0.7
	creature.hurtbox.receive_hit(hit)
	assert_bool(creature.is_stunned()).is_true()
	assert_float(creature.stun.time_left).is_equal_approx(0.7, 0.0001)


func test_revive_clears_the_stun() -> void:
	var creature: VoidCreature = auto_free(VOID.instantiate())
	add_child(creature)
	creature.set_physics_process(false)
	creature.health.take_damage(10000.0)
	creature.revive()
	creature.stun.stun(1.0)
	creature.revive()
	assert_bool(creature.is_stunned()).is_false()


func test_stunned_void_drops_attack_block_and_parry() -> void:
	var creature: VoidCreature = auto_free(VOID.instantiate())
	add_child(creature)
	creature.set_physics_process(false)
	var brain: EntityController = auto_free(EntityController.new())
	creature.add_child(brain)
	creature.controller = brain
	brain.block_override = true
	creature._update_actions(1.0 / 60.0)
	assert_bool(creature.parry.is_window_open()).is_true()
	creature.stun.stun(1.0)
	brain.attack_override = true
	creature._update_actions(1.0 / 60.0)
	assert_bool(creature.parry.is_busy()).is_false()
	assert_bool(creature.attack.is_busy()).is_false()
	# Still held after the stun: neither counts until let go.
	creature.stun.clear()
	creature._update_actions(1.0 / 60.0)
	assert_bool(creature.attack.is_busy()).is_false()
	assert_bool(creature.parry.is_busy()).is_false()
