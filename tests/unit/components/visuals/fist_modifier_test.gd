extends GdUnitTestSuite
## The mitten hands close into fists while holding a weapon or punching.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const DAGGER := preload("res://items/weapons/generic_dagger.tres")


func _spawn() -> VoidCreature:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	return creature


func _settle(creature: VoidCreature) -> void:
	for i in 20:
		creature.visual._process(1.0 / 60.0)


func test_each_model_copy_has_a_fist_modifier_that_finds_both_finger_bones() -> void:
	var creature := _spawn()
	for copy in creature.visual.get_model_copies():
		var modifiers: Array = (copy[0] as Node).find_children("*", "FistModifier", true, false)
		assert_int(modifiers.size()).is_equal(1)
		var modifier := modifiers[0] as FistModifier
		var skeleton := modifier.get_skeleton()
		assert_int(modifier._bone(skeleton, &"Left")).is_greater_equal(0)
		assert_int(modifier._bone(skeleton, &"Right")).is_greater_equal(0)
	creature.free()


func test_hands_are_open_by_default() -> void:
	var creature := _spawn()
	_settle(creature)
	assert_float(creature.visual.get_fist(&"Right")).is_equal(0.0)
	assert_float(creature.visual.get_fist(&"Left")).is_equal(0.0)
	creature.free()


func _assert_fists(creature: VoidCreature, amount: float, left: float = -1.0) -> void:
	_settle(creature)
	assert_float(creature.visual.get_fist(&"Left")).is_equal(amount if left < 0.0 else left)
	assert_float(creature.visual.get_fist(&"Right")).is_equal(amount)


func test_drawn_one_handed_weapon_closes_the_right_hand_only() -> void:
	for data: WeaponData in [SWORD, DAGGER]:
		var creature := _spawn()
		creature.weapon.equip(data)
		creature.weapon_visual.draw(false)
		_assert_fists(creature, 1.0, 0.0)
		creature.weapon_visual.sheathe(false)
		_assert_fists(creature, 0.0)
		creature.weapon_visual.draw(false)
		creature.weapon.unequip()
		_assert_fists(creature, 0.0)
		creature.free()


func test_drawn_two_handed_weapon_closes_both_hands() -> void:
	var creature := _spawn()
	var data := SWORD.duplicate() as WeaponData
	data.two_handed = true
	creature.weapon.equip(data)
	creature.weapon_visual.draw(false)
	_assert_fists(creature, 1.0)
	creature.free()


func test_finishing_a_punch_leaves_a_drawn_weapons_hands_closed() -> void:
	var creature := _spawn()
	var animator := creature.get_node("CombatAnimator") as CombatAnimator
	creature.weapon.equip(DAGGER)
	creature.weapon_visual.draw(false)
	animator._bare_fists = true  # a punch was still under way
	animator._on_attack_finished()
	_assert_fists(creature, 1.0, 0.0)
	creature.free()


func test_rebuilding_the_model_mid_punch_keeps_the_fists_closed() -> void:
	var creature := _spawn()
	creature.attack.update(true, 0.0)
	creature.attack.update(false, 0.016)
	creature.weapon_visual.rebuild()
	_assert_fists(creature, 1.0)
	creature.free()


func test_punching_closes_both_hands_until_the_attack_ends() -> void:
	var creature := _spawn()
	creature.attack.update(true, 0.0)
	creature.attack.update(false, 0.016)
	_settle(creature)
	assert_float(creature.visual.get_fist(&"Left")).is_equal(1.0)
	assert_float(creature.visual.get_fist(&"Right")).is_equal(1.0)
	for i in 60:
		creature.attack.update(false, 1.0 / 60.0)
	_settle(creature)
	assert_float(creature.visual.get_fist(&"Right")).is_equal(0.0)
	creature.free()


func test_curl_bends_the_finger_toward_the_palm() -> void:
	var creature := _spawn()
	var modifier := (
		creature.visual.get_model().find_children("*", "FistModifier", true, false)[0]
		as FistModifier
	)
	var skeleton := modifier.get_skeleton()
	var bone := modifier._bone(skeleton, &"Right")
	var axis: Vector3 = modifier._axes[&"Right"]
	# Turning the finger's direction about the axis by a positive angle points it down.
	var rest := skeleton.get_bone_global_rest(bone)
	var along := (
		(rest.origin - skeleton.get_bone_global_rest(skeleton.get_bone_parent(bone)).origin)
		. normalized()
	)
	var axis_model := (rest.basis * axis).normalized()
	assert_float(along.rotated(axis_model, deg_to_rad(90.0)).y).is_less(-0.5)
	creature.free()


func test_equipping_mid_punch_opens_both_hands() -> void:
	var creature := _spawn()
	creature.attack.update(true, 0.0)
	creature.attack.update(false, 0.016)
	_settle(creature)
	creature.weapon.equip(SWORD)
	_settle(creature)
	assert_float(creature.visual.get_fist(&"Left")).is_equal(0.0)
	assert_float(creature.visual.get_fist(&"Right")).is_equal(0.0)
	creature.free()


func test_rebuilding_the_model_replaces_the_fist_modifiers() -> void:
	var creature := _spawn()
	creature.visual.model_scene = creature.visual.model_scene
	creature.visual.set_fist(&"Right", true)
	_settle(creature)
	assert_int(creature.visual._fist_modifiers.size()).is_equal(2)
	for modifier in creature.visual._fist_modifiers:
		assert_float(modifier.amounts[&"Right"]).is_equal(1.0)
	creature.free()


func test_fist_folds_the_fingertips_back_over_the_palm() -> void:
	var creature := _spawn()
	var modifier := (
		creature.visual.get_model().find_children("*", "FistModifier", true, false)[0]
		as FistModifier
	)
	var skeleton := modifier.get_skeleton()
	for side: StringName in [&"Left", &"Right"]:
		var bone := modifier._bone(skeleton, side)
		assert_int(modifier._tips[side]).is_greater_equal(0)
		var rest := skeleton.get_bone_global_rest(bone)
		var along := (
			(rest.origin - skeleton.get_bone_global_rest(skeleton.get_bone_parent(bone)).origin)
			. normalized()
		)
		var tip_axis: Vector3 = (
			(skeleton.get_bone_global_rest(modifier._tips[side]).basis * modifier._tip_axes[side])
			. normalized()
		)
		var bend := deg_to_rad(modifier.curl_degrees + modifier.tip_curl_degrees)
		assert_float(along.rotated(tip_axis, bend).dot(along)).is_less(-0.5)
	creature.free()
