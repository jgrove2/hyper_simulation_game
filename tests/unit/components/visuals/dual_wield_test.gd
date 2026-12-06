extends GdUnitTestSuite
## Dual wielding: a dagger in the off hand. Its scabbard sits on the other
## hip from a main-hand dagger, it draws after the main weapon (with the
## mirrored draw) and goes back first, and the dagger's dual-wield attacks
## play while both hands are armed.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const DAGGER := preload("res://items/weapons/generic_dagger.tres")
const SHIELD := preload("res://items/shields/wooden_shield.tres")


func _spawn() -> VoidCreature:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	return creature


func _main(creature: VoidCreature) -> WeaponVisualComponent:
	return creature.get_node("WeaponVisualComponent") as WeaponVisualComponent


func _off(creature: VoidCreature) -> WeaponVisualComponent:
	return creature.get_node("OffHandWeaponVisualComponent") as WeaponVisualComponent


func _dual(creature: VoidCreature) -> void:
	creature.weapon.equip(SWORD)
	creature.off_hand.equip_weapon(DAGGER)


## Steps both hands' draw and sheathe [param seconds].
func _run(creature: VoidCreature, seconds: float) -> void:
	for i in int(seconds * 60.0):
		_main(creature)._process(1.0 / 60.0)
		_off(creature)._process(1.0 / 60.0)


## Position of [param node] in its model copy's space (front +Z, left +X).
func _in_model(node: Node3D) -> Vector3:
	var root := node
	while root != null and root.name != "Model":
		root = root.get_parent() as Node3D
	return root.global_transform.affine_inverse() * node.global_position


func test_off_hand_takes_a_weapon_or_a_shield_not_both() -> void:
	var off_hand := auto_free(OffHandComponent.new()) as OffHandComponent
	off_hand.equip(SHIELD)
	off_hand.equip_weapon(DAGGER)
	assert_object(off_hand.shield).is_null()
	assert_object(off_hand.weapon).is_same(DAGGER)
	off_hand.equip(SHIELD)
	assert_object(off_hand.weapon).is_null()
	assert_object(off_hand.shield).is_same(SHIELD)


func test_main_hand_dagger_hangs_on_the_left_hip_and_draws_like_the_sword() -> void:
	var creature := _spawn()
	creature.weapon.equip(DAGGER)
	for node in _main(creature).get_weapon_nodes():
		assert_float(_in_model(node).x).is_greater(0.05)  # left side
	assert_str(String(DAGGER.draw_clip)).is_equal(String(SWORD.draw_clip))
	creature.free()


func test_off_hand_dagger_hangs_on_the_right_hip_and_draws_into_the_left_hand() -> void:
	var creature := _spawn()
	_dual(creature)
	var off := _off(creature)
	assert_int(off.get_weapon_nodes().size()).is_equal(2)
	for node in off.get_weapon_nodes():
		assert_float(_in_model(node).x).is_less(-0.05)  # right side
	off.draw(false)
	for node in off.get_weapon_nodes():
		var attachment := node.get_parent() as BoneAttachment3D
		assert_str(String(attachment.bone_name)).is_equal("LeftHand")
	creature.free()


func test_sword_draws_first_then_the_dagger_with_the_mirrored_draw() -> void:
	var creature := _spawn()
	_dual(creature)
	var main := _main(creature)
	var off := _off(creature)
	main.toggle()
	assert_bool(main.is_drawing()).is_true()
	assert_bool(off.is_drawing()).is_false()
	assert_bool(main.is_ready_to_attack()).is_false()
	_run(creature, 1.0)
	assert_bool(main.drawn).is_true()
	assert_bool(off.is_drawing()).is_true()
	assert_str(String(creature.visual.get_action_clip())).is_equal("sword_draw_left")
	assert_bool(main.is_ready_to_attack()).is_false()
	_run(creature, 1.0)
	assert_bool(off.drawn).is_true()
	assert_bool(main.is_ready_to_attack()).is_true()
	creature.free()


func test_sheathing_puts_the_dagger_away_before_the_sword() -> void:
	var creature := _spawn()
	_dual(creature)
	var main := _main(creature)
	var off := _off(creature)
	main.draw(false)
	assert_bool(off.drawn).is_true()
	main.toggle()
	assert_bool(off.is_sheathing()).is_true()
	assert_bool(main.is_sheathing()).is_false()
	assert_bool(main.drawn).is_true()
	_run(creature, 1.0)
	assert_bool(off.drawn).is_false()
	assert_bool(main.drawn).is_true()
	# The dagger's release, then the sword goes back.
	_run(creature, 1.0)
	assert_bool(main.is_sheathing()).is_true()
	_run(creature, 2.0)
	assert_bool(main.drawn).is_false()
	creature.free()


func test_both_hands_armed_play_the_daggers_dual_wield_attacks() -> void:
	var creature := _spawn()
	creature.set_physics_process(false)
	_dual(creature)
	_main(creature).draw(false)
	creature.attack.update(true, 0.0)
	creature.attack.update(false, 1.0 / 60.0)
	assert_str(String(creature.visual.get_action_clip())).is_equal(
		String(DAGGER.dual_wield_light_attacks[0].clip)
	)
	creature.free()
