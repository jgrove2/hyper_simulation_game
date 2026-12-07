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
	_release()
	assert_array(_struck).contains_exactly([WeaponComponent.AttackKind.HEAVY])
	assert_int(_attack.phase).is_equal(MeleeAttackComponent.Phase.RECOVERY)


## Lets go of the button and runs through the heavy's release swing.
func _release() -> void:
	_attack.update(false, STEP)
	_run(false, SWORD.heavy_release_time + STEP)


func test_released_heavy_swings_before_it_strikes() -> void:
	var strike_in: Array[float] = []
	_attack.strike_in.connect(func(seconds: float) -> void: strike_in.append(seconds))
	_run(true, _attack.hold_threshold + SWORD.heavy_charge_time * 0.5)
	var charge := _attack.charge
	_attack.update(false, STEP)
	# The swing: committed, no longer charging, charge kept, no hit yet.
	assert_bool(_attack.releasing).is_true()
	assert_bool(_attack.is_charging_heavy()).is_false()
	assert_bool(_attack.is_committed()).is_true()
	assert_float(_attack.charge).is_equal_approx(charge, 0.05)
	assert_array(_struck).is_empty()
	assert_array(strike_in).has_size(1)
	assert_float(strike_in[0]).is_equal_approx(SWORD.heavy_release_time, 0.001)
	_run(false, SWORD.heavy_release_time * 0.5)
	assert_array(_struck).is_empty()
	_run(false, SWORD.heavy_release_time * 0.5 + STEP)
	assert_array(_struck).contains_exactly([WeaponComponent.AttackKind.HEAVY])
	assert_bool(_attack.releasing).is_false()


func test_heavy_with_no_release_time_strikes_on_release() -> void:
	var quick := SWORD.duplicate() as WeaponData
	quick.heavy_release_time = 0.0
	_weapon.equip(quick)
	_run(true, _attack.hold_threshold + 3 * STEP)
	_attack.update(false, STEP)
	assert_array(_struck).contains_exactly([WeaponComponent.AttackKind.HEAVY])


func test_heavy_can_be_held_forever_and_charge_caps() -> void:
	_run(true, _attack.hold_threshold + 3 * STEP)
	_run(true, SWORD.heavy_charge_time * 10.0)
	assert_array(_struck).is_empty()
	assert_bool(_attack.is_charging_heavy()).is_true()
	assert_float(_attack.charge).is_equal(1.0)
	assert_bool(_facing.locked).is_true()
	_release()
	assert_int(_struck.size()).is_equal(1)


func test_heavy_released_at_once_still_strikes_with_low_charge() -> void:
	var hits: Array[HitData] = []
	_weapon.attack_performed.connect(
		func(_k: WeaponComponent.AttackKind, hit: HitData) -> void: hits.append(hit)
	)
	_run(true, _attack.hold_threshold + 3 * STEP)
	assert_bool(_attack.is_charging_heavy()).is_true()
	_release()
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


func test_holding_through_a_swing_does_not_attack_again() -> void:
	# One press held from the start: a heavy, struck on release...
	_run(true, 1.0)
	_release()
	assert_int(_struck.size()).is_equal(1)
	# ...and nothing more while nothing new is pressed.
	_run(false, 3.0)
	assert_int(_started.size()).is_equal(1)


func test_press_in_early_recovery_waits_for_the_cancel_window() -> void:
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	_run(false, SWORD.light_strike_time)
	assert_int(_attack.phase).is_equal(MeleeAttackComponent.Phase.RECOVERY)
	# Early recovery: committed, the press is only remembered.
	assert_bool(_attack.is_committed()).is_true()
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	assert_bool(_attack.has_buffered_press()).is_true()
	assert_int(_started.size()).is_equal(1)
	# The window opens: the rest of the recovery is cut and the next swing starts.
	_run(false, SWORD.light_recovery * SWORD.cancel_window)
	assert_int(_started.size()).is_equal(2)
	assert_int(_finished).is_equal(1)
	assert_bool(_attack.is_attacking()).is_true()


func test_buffered_press_held_into_the_window_charges_a_heavy() -> void:
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	_run(false, SWORD.light_strike_time + SWORD.light_recovery * 0.3)
	_run(true, SWORD.light_recovery * 0.3 + _attack.hold_threshold + 0.05)
	assert_int(_started.size()).is_equal(2)
	assert_int(_started[1]).is_equal(WeaponComponent.AttackKind.HEAVY)


func test_press_too_long_before_the_window_is_forgotten() -> void:
	_attack.buffer_time = 0.05
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	_run(false, SWORD.light_strike_time)
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	_run(false, SWORD.light_recovery + 0.1)
	assert_int(_started.size()).is_equal(1)
	assert_int(_attack.phase).is_equal(MeleeAttackComponent.Phase.READY)


func test_dodge_cancels_only_late_recovery() -> void:
	_attack.update(true, STEP)
	_attack.update(false, STEP)
	_run(false, SWORD.light_strike_time + SWORD.light_recovery * 0.2)
	assert_bool(_attack.try_cancel_recovery()).is_false()
	assert_bool(_facing.locked).is_true()
	_run(false, SWORD.light_recovery * 0.5)
	assert_bool(_attack.is_in_cancel_window()).is_true()
	assert_bool(_attack.is_committed()).is_false()
	assert_bool(_attack.try_cancel_recovery()).is_true()
	assert_int(_attack.phase).is_equal(MeleeAttackComponent.Phase.READY)
	assert_bool(_facing.locked).is_false()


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


# --- Weapon contact ------------------------------------------------------------------


## A hitbox tracking a blade that stays where [member _blade] says.
var _blade: Array[PackedVector3Array] = []


func _tracked_hitbox() -> HitboxComponent:
	var hitbox := HitboxComponent.new()
	hitbox.segment_source = func() -> Array[PackedVector3Array]: return _blade
	hitbox.set_physics_process(false)
	_root.add_child(hitbox)
	_attack.hitbox = hitbox
	_blade = [PackedVector3Array([Vector3(0.3, 1, 0), Vector3(1.2, 1, 0)])]
	return hitbox


func test_active_frames_make_the_weapon_live_once_and_spend_stamina_once() -> void:
	var hitbox := _tracked_hitbox()
	var before := _stamina.current_stamina
	_run(true, STEP)
	_run(false, STEP)
	assert_bool(_attack.is_attacking()).is_true()
	_attack.begin_active()
	assert_bool(_attack.is_live()).is_true()
	assert_object(hitbox.swing_hit).is_not_null()
	var hit := hitbox.swing_hit
	_attack.begin_active()
	assert_object(hitbox.swing_hit).is_same(hit)
	_run(false, SWORD.light_strike_time + STEP)
	# The strike keeps the live hit: no second one, no second cost.
	assert_object(hitbox.swing_hit).is_same(hit)
	assert_float(_stamina.current_stamina).is_equal_approx(
		before - _weapon.get_stamina_cost(WeaponComponent.AttackKind.LIGHT), 0.001
	)
	assert_array(_struck).has_size(1)
	_attack.end_active()
	assert_bool(_attack.is_live()).is_false()


func test_no_active_frames_means_live_from_the_strike_to_the_end() -> void:
	var hitbox := _tracked_hitbox()
	_run(true, STEP)
	_run(false, SWORD.light_strike_time + 2 * STEP)
	assert_int(_attack.phase).is_equal(MeleeAttackComponent.Phase.RECOVERY)
	assert_bool(_attack.is_live()).is_true()
	_run(false, SWORD.light_recovery + STEP)
	assert_bool(hitbox.is_swinging()).is_false()


func test_a_charging_heavy_is_not_live() -> void:
	_tracked_hitbox()
	_run(true, _attack.hold_threshold + 2 * STEP)
	assert_bool(_attack.is_charging_heavy()).is_true()
	_attack.begin_active()
	assert_bool(_attack.is_live()).is_false()


func test_a_contact_freezes_on_impact_and_a_perfect_parry_ends_the_swing() -> void:
	var hitbox := _tracked_hitbox()
	var impacts: Array = []
	_attack.impact.connect(func(hit: HitData, _t: Array[HurtboxComponent]) -> void: impacts.append(hit))
	var stuns: Array = []
	_attack.stunned.connect(func(seconds: float) -> void: stuns.append(seconds))
	_run(true, STEP)
	_run(false, STEP)
	_attack.begin_active()
	var target := HurtboxComponent.new()
	_root.add_child(target)
	var hit := hitbox.swing_hit
	hitbox.contact_made.emit(target, hit, 5.0)
	assert_array(impacts).has_size(1)
	hit.parried = true
	hit.perfect_parry = true
	hit.parry_stun_duration = 1.5
	hitbox.contact_made.emit(target, hit, 0.0)
	assert_array(stuns).contains_exactly([1.5])
	assert_int(_attack.phase).is_equal(MeleeAttackComponent.Phase.READY)
	assert_bool(hitbox.is_swinging()).is_false()


func test_untracked_weapon_strikes_the_area_at_once() -> void:
	var hitbox := _tracked_hitbox()
	hitbox.track_weapon = false
	_run(true, STEP)
	_run(false, STEP)
	_attack.begin_active()
	assert_bool(_attack.is_live()).is_false()
	_run(false, SWORD.light_strike_time + STEP)
	assert_array(_struck).has_size(1)
	assert_bool(hitbox.is_swinging()).is_false()
