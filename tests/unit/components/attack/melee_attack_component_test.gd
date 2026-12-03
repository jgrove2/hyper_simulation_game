extends GdUnitTestSuite
## MeleeAttackComponent: tap for light, hold for heavy, strikes, stamina and locked facing.

const SWORD := preload("res://items/weapons/generic_sword.tres")
const FISTS := preload("res://items/weapons/fists.tres")
const STEP := 1.0 / 60.0

var _root: Node
var _attack: MeleeAttackComponent
var _weapon: WeaponComponent
var _facing: FacingComponent
var _stamina: StaminaComponent
var _started: Array = []
var _struck: Array = []
var _finished: int = 0


func before_test() -> void:
	_root = Node3D.new()
	add_child(_root)
	_stamina = StaminaComponent.new()
	_stamina.set_physics_process(false)
	_weapon = WeaponComponent.new()
	_weapon.stamina = _stamina
	_weapon.unarmed = FISTS
	_weapon.known_skills = [&"swords"]
	_weapon.equip(SWORD)
	_facing = FacingComponent.new()
	_attack = MeleeAttackComponent.new()
	_attack.weapon = _weapon
	_attack.facing = _facing
	_attack.stamina = _stamina
	for child: Node in [_stamina, _weapon, _facing, _attack]:
		_root.add_child(child)
	_started = []
	_struck = []
	_finished = 0
	_attack.attack_started.connect(
		func(kind: WeaponComponent.AttackKind) -> void: _started.append(kind)
	)
	_attack.struck.connect(
		func(kind: WeaponComponent.AttackKind, _t: Array[HurtboxComponent]) -> void:
			_struck.append(kind)
	)
	_attack.attack_finished.connect(func() -> void: _finished += 1)


func after_test() -> void:
	_root.free()


func _run(held: bool, seconds: float) -> void:
	var steps := int(ceil(seconds / STEP))
	for i in steps:
		_attack.update(held, STEP)


func test_tap_is_a_light_attack_that_strikes_quickly() -> void:
	_run(true, 0.05)
	assert_array(_started).is_empty()
	_attack.update(false, STEP)
	assert_array(_started).contains_exactly([WeaponComponent.AttackKind.LIGHT])
	assert_bool(_attack.is_attacking()).is_true()
	_run(false, SWORD.light_strike_time + STEP)
	assert_array(_struck).contains_exactly([WeaponComponent.AttackKind.LIGHT])


func test_hold_is_a_heavy_attack_that_strikes_on_release() -> void:
	_run(true, _attack.hold_threshold + 3 * STEP)
	assert_array(_started).contains_exactly([WeaponComponent.AttackKind.HEAVY])
	assert_bool(_attack.is_charging_heavy()).is_true()
	_run(true, SWORD.heavy_charge_time * 0.5)
	assert_array(_struck).is_empty()
	assert_float(_attack.charge).is_between(0.3, 0.7)
	_attack.update(false, STEP)
	assert_array(_struck).contains_exactly([WeaponComponent.AttackKind.HEAVY])
	assert_int(_attack.phase).is_equal(MeleeAttackComponent.Phase.RECOVERY)


func test_heavy_can_be_held_forever_and_charge_caps() -> void:
	_run(true, _attack.hold_threshold + 3 * STEP)
	_run(true, SWORD.heavy_charge_time * 10.0)
	assert_array(_struck).is_empty()
	assert_bool(_attack.is_charging_heavy()).is_true()
	assert_float(_attack.charge).is_equal(1.0)
	assert_bool(_facing.locked).is_true()
	_attack.update(false, STEP)
	assert_int(_struck.size()).is_equal(1)


func test_heavy_released_at_once_still_strikes_with_low_charge() -> void:
	var hits: Array[HitData] = []
	_weapon.attack_performed.connect(
		func(_k: WeaponComponent.AttackKind, hit: HitData) -> void: hits.append(hit)
	)
	_run(true, _attack.hold_threshold + 3 * STEP)
	assert_bool(_attack.is_charging_heavy()).is_true()
	_attack.update(false, STEP)
	assert_int(hits.size()).is_equal(1)
	assert_bool(hits[0].is_heavy).is_true()
	assert_float(hits[0].amount).is_less(SWORD.base_damage * SWORD.heavy_damage_multiplier)
	assert_float(hits[0].amount).is_greater(SWORD.base_damage)


func test_strike_spends_stamina() -> void:
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	_run(false, SWORD.light_strike_time + STEP)
	assert_float(_stamina.current_stamina).is_equal_approx(
		_stamina.max_stamina - SWORD.light_stamina_cost, 0.01
	)


func test_facing_locked_from_start_to_recovery() -> void:
	_attack.update(true, STEP)
	assert_bool(_facing.locked).is_false()
	_attack.update(false, STEP)
	assert_bool(_facing.locked).is_true()
	_run(false, SWORD.light_strike_time + SWORD.light_recovery * 0.5)
	assert_bool(_facing.locked).is_true()
	_run(false, SWORD.light_recovery)
	assert_bool(_facing.locked).is_false()
	assert_int(_finished).is_equal(1)
	assert_int(_attack.phase).is_equal(MeleeAttackComponent.Phase.READY)


func test_holding_through_recovery_does_not_attack_again() -> void:
	_run(true, 1.0)
	_attack.update(false, STEP)
	# Pressed again during recovery and kept held: no second attack.
	_run(true, 3.0)
	assert_int(_started.size()).is_equal(1)
	assert_int(_struck.size()).is_equal(1)


func test_strike_uses_locked_aim() -> void:
	_facing.face_towards(Vector3.RIGHT)
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	_facing.face_towards(Vector3.LEFT)
	assert_vector(_facing.aim_vector).is_equal(Vector3.RIGHT)


func test_heavy_charge_plays_slower_then_holds_the_pose() -> void:
	_run(true, _attack.hold_threshold + 3 * STEP)
	assert_float(_attack.get_animation_speed()).is_equal_approx(
		SWORD.light_strike_time / SWORD.heavy_charge_time, 0.001
	)
	_run(true, SWORD.heavy_charge_time + STEP)
	assert_float(_attack.get_animation_speed()).is_equal(0.0)
	_attack.update(false, STEP)
	assert_float(_attack.get_animation_speed()).is_equal(1.0)


func test_exhausted_attacks_are_slower() -> void:
	_stamina.drain(_stamina.max_stamina)
	assert_bool(_stamina.is_exhausted()).is_true()
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	_run(false, SWORD.light_strike_time + STEP)
	assert_array(_struck).is_empty()
	_run(false, SWORD.light_strike_time / _stamina.exhausted_attack_speed_multiplier)
	assert_int(_struck.size()).is_equal(1)


func test_cancel_unlocks_without_striking() -> void:
	_run(true, _attack.hold_threshold + 3 * STEP)
	_attack.cancel()
	assert_bool(_facing.locked).is_false()
	_run(false, 1.0)
	assert_array(_struck).is_empty()
	assert_int(_finished).is_equal(1)


func test_strike_in_reports_time_to_the_strike() -> void:
	var times := []
	_attack.strike_in.connect(func(s: float) -> void: times.append(s))
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	assert_array(times).has_size(1)
	assert_float(times[0]).is_equal_approx(SWORD.light_strike_time, 0.001)
	_run(false, 2.0)
	# A heavy strikes on release, so its strike time is unknown: no signal.
	_run(true, _attack.hold_threshold + 3 * STEP)
	assert_array(times).has_size(1)


## Stands in for a swing that the target parries.
class ParriedHitbox:
	extends HitboxComponent
	var perfect: bool = false

	func strike(
		hit: HitData, _direction: Vector3, _radius: float, _arc: float
	) -> Array[HurtboxComponent]:
		hit.parried = true
		hit.perfect_parry = perfect
		hit.parry_stun_duration = 1.5 if perfect else 0.0
		return []


func _parried_swing(perfect: bool) -> StunComponent:
	var hitbox := ParriedHitbox.new()
	hitbox.perfect = perfect
	_root.add_child(hitbox)
	_attack.hitbox = hitbox
	var stun := StunComponent.new()
	stun.set_physics_process(false)
	_root.add_child(stun)
	_attack.stunned.connect(stun.stun)
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	_run(false, SWORD.light_strike_time + STEP)
	return stun


func test_perfect_parry_cuts_the_swing_and_stuns_the_attacker() -> void:
	var parries: Array = []
	_attack.parried.connect(func(hit: HitData) -> void: parries.append(hit.perfect_parry))
	var stun := _parried_swing(true)
	assert_array(parries).contains_exactly([true])
	assert_int(_attack.phase).is_equal(MeleeAttackComponent.Phase.READY)
	assert_int(_finished).is_equal(1)
	assert_bool(_facing.locked).is_false()
	assert_bool(stun.is_stunned()).is_true()
	assert_float(stun.time_left).is_equal_approx(1.5, 0.0001)


func test_normal_parry_only_plays_the_recovery() -> void:
	var stun := _parried_swing(false)
	assert_int(_attack.phase).is_equal(MeleeAttackComponent.Phase.RECOVERY)
	assert_bool(stun.is_stunned()).is_false()
