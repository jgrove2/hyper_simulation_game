extends GdUnitTestSuite
## A dagger thrust (dagger_stab with its grip turn): contact lands on the strike.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const DAGGER := preload("res://items/weapons/generic_dagger.tres")


func _stab() -> AttackAnimation:
	var stab := AttackAnimation.new()
	stab.clip = &"dagger_stab"
	stab.start_time = 0.5
	stab.contact_time = 0.8
	stab.end_time = 1.1
	stab.grip_rotation_degrees = Vector3(0.0, 0.0, -70.0)
	return stab


func _dagger() -> WeaponData:
	var dagger := DAGGER.duplicate() as WeaponData
	var attacks: Array[AttackAnimation] = [_stab()]
	dagger.light_attacks = attacks
	return dagger


func test_light_stabs_with_the_point_forward_at_the_strike() -> void:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	creature.set_physics_process(false)
	var dagger := _dagger()
	creature.weapon.equip(dagger)
	var animator := creature.get_node("CombatAnimator") as CombatAnimator
	var visual := creature.weapon_visual
	visual.draw(false)
	var struck := [false]
	creature.attack.struck.connect(
		func(_k: WeaponComponent.AttackKind, _t: Array[HurtboxComponent]) -> void: struck[0] = true
	)
	var held := visual.get_weapon_nodes()[0].transform
	creature.attack.update(true, 0.0)
	creature.attack.update(false, 0.016)
	assert_str(String(creature.model.get_action_clip())).is_equal("dagger_stab")
	for i in 60:
		if struck[0]:
			break
		creature.attack.update(false, 1.0 / 60.0)
		animator._process(1.0 / 60.0)
		creature.model._process(1.0 / 60.0)
		visual._process(1.0 / 60.0)
	assert_bool(struck[0]).is_true()
	assert_float(creature.model.get_action_time()).is_equal_approx(
		dagger.light_attacks[0].contact_time, 0.06
	)
	# The grip has fully turned by the strike, and turns back afterwards.
	var turned := held.basis.y.angle_to(visual.get_weapon_nodes()[0].transform.basis.y)
	assert_float(rad_to_deg(turned)).is_equal_approx(70.0, 1.0)
	for i in 60:
		creature.attack.update(false, 1.0 / 60.0)
		animator._process(1.0 / 60.0)
		creature.model._process(1.0 / 60.0)
		visual._process(1.0 / 60.0)
	(
		assert_float(held.basis.y.angle_to(visual.get_weapon_nodes()[0].transform.basis.y))
		. is_equal_approx(0.0, 0.01)
	)
	creature.free()


## Contact is at (nearly) the furthest the hand reaches during the attack.
func test_contact_frame_is_at_full_reach() -> void:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	creature.set_physics_process(false)
	var stab: AttackAnimation = _stab()
	var best := -INF
	var at_contact := -INF
	creature.weapon.equip(_dagger())
	creature.weapon_visual.draw(false)
	var held := creature.weapon_visual.get_weapon_nodes()[0]
	var root := creature.model.get_model()
	for i in 7:
		var time := lerpf(stab.start_time, stab.end_time, i / 6.0)
		for t: float in [time, stab.contact_time]:
			creature.model.play_action(stab.clip, t, 0.0, false, 0.02, 0.2)
			for f in 40:
				await get_tree().process_frame
			# The held weapon, not the bone: it follows the torso modifier too.
			var reach := (root.global_transform.affine_inverse() * held.global_position).z
			best = maxf(best, reach)
			if t == stab.contact_time:
				at_contact = reach
	assert_float(at_contact).is_greater(best * 0.93)
	assert_float(at_contact).is_greater(0.5)
	creature.free()


## Light combo: slash, backhand slash, then the stab with the point forward.
func test_three_presses_slash_slash_stab() -> void:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	creature.set_physics_process(false)
	creature.weapon.equip(DAGGER)
	creature.weapon_visual.draw(false)
	var animator := creature.get_node("CombatAnimator") as CombatAnimator
	var played: Array[String] = []
	for press in 3:
		creature.attack.update(true, 0.0)
		creature.attack.update(false, 1.0 / 60.0)
		played.append(String(creature.model.get_action_clip()))
		for i in 120:
			if not creature.attack.is_busy():
				break
			creature.attack.update(false, 1.0 / 60.0)
			animator._process(1.0 / 60.0)
			creature.model._process(1.0 / 60.0)
		assert_bool(creature.attack.is_busy()).is_false()
	assert_array(played).contains_exactly(["sword_light_a", "sword_light_b", "dagger_stab"])
	assert_vector(DAGGER.light_attacks[2].grip_rotation_degrees).is_equal(Vector3(0.0, 0.0, -45.0))
	creature.free()
