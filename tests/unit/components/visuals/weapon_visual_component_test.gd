extends GdUnitTestSuite
## The equipped weapon shown on a void creature: on the hip when sheathed, in
## the right hand when drawn, in both model copies, toon shaded when drawn.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const SPEAR := preload("res://items/weapons/generic_spear.tres")


func _spawn() -> VoidCreature:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	return creature


func _visual(creature: VoidCreature) -> WeaponVisualComponent:
	return creature.get_node("WeaponVisualComponent") as WeaponVisualComponent


## Position of [param node] in its model copy's space (front +Z, left +X).
func _in_model(node: Node3D) -> Vector3:
	var root := node
	while root != null and root.name != "Model":
		root = root.get_parent() as Node3D
	return root.global_transform.affine_inverse() * node.global_position


func test_fists_show_nothing() -> void:
	var creature := _spawn()
	assert_int(_visual(creature).get_weapon_nodes().size()).is_equal(0)
	creature.free()


func test_equipped_sword_hangs_on_the_left_hip_in_both_copies() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	var visual := _visual(creature)
	assert_int(visual.get_weapon_nodes().size()).is_equal(2)
	assert_int(visual.get_sheath_nodes().size()).is_equal(2)
	assert_bool(visual.drawn).is_false()
	for node in visual.get_weapon_nodes():
		assert_str(String(node.get_parent().name)).is_equal("HolsterPoint")
		var p := _in_model(node)
		assert_float(p.x).is_greater(0.05)  # left side
		assert_float(p.y).is_between(0.6, 1.1)  # about waist height
	creature.free()


func test_drawn_sword_is_in_the_right_hand() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	var visual := _visual(creature)
	visual.draw(false)
	for node in visual.get_weapon_nodes():
		var attachment := node.get_parent() as BoneAttachment3D
		assert_object(attachment).is_not_null()
		assert_str(String(attachment.bone_name)).is_equal("RightHand")
	creature.free()


func test_equipped_spear_is_on_the_back_in_both_copies() -> void:
	var creature := _spawn()
	creature.weapon.equip(SPEAR)
	var visual := _visual(creature)
	assert_object(visual.get_shown_weapon()).is_same(SPEAR)
	assert_int(visual.get_weapon_nodes().size()).is_equal(2)
	for node in visual.get_weapon_nodes():
		assert_bool(node.is_visible_in_tree()).is_true()
		var attachment := node.get_parent().get_parent() as BoneAttachment3D
		assert_str(String(attachment.bone_name)).is_equal("UpperChest")
		var p := _in_model(node)
		assert_float(p.z).is_less(-0.05)  # behind the body
		assert_float(p.y).is_between(1.0, 1.6)  # across the upper back
	creature.free()


func test_drawn_spear_is_in_the_right_hand_and_strikes_with_its_head() -> void:
	var creature := _spawn()
	creature.weapon.equip(SPEAR)
	var visual := _visual(creature)
	visual.draw(false)
	assert_int(visual.get_weapon_nodes().size()).is_equal(2)
	for node in visual.get_weapon_nodes():
		assert_bool(node.is_visible_in_tree()).is_true()
		var attachment := node.get_parent() as BoneAttachment3D
		assert_str(String(attachment.bone_name)).is_equal("RightHand")
	# The hitbox sweeps the spearhead, not the whole shaft.
	var blade := visual.get_blade_segment()
	assert_int(blade.size()).is_equal(2)
	assert_float(blade[0].distance_to(blade[1])).is_between(0.2, 0.35)
	creature.free()


func test_drawn_copy_is_toon_shaded() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	# Without pixel art the game-world copy (the second) is the drawn one.
	var drawn := 1 if creature.visual.pixel_mode == PixelModel.PixelMode.OFF else 0
	var drawn_copy := _visual(creature).get_weapon_nodes()[drawn]
	var meshes := drawn_copy.find_children("*", "MeshInstance3D", true, false)
	assert_int(meshes.size()).is_greater(0)
	var mesh := meshes[0] as MeshInstance3D
	assert_object(mesh.get_surface_override_material(0)).is_instanceof(ShaderMaterial)
	creature.free()


## Safety net: an attack started past the creature's input snaps the weapon out.
func test_direct_attack_draws_and_it_sheathes_after_the_delay() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	var visual := _visual(creature)
	visual.auto_sheathe_delay = 0.5
	creature.attack.update(true, 0.0)
	creature.attack.update(false, 0.016)  # tap -> light attack starts
	assert_bool(visual.drawn).is_true()
	for i in 120:
		creature.attack.update(false, 1.0 / 60.0)
	assert_bool(creature.attack.is_busy()).is_false()
	visual._process(0.6)  # delay over: the sheathe clip starts
	assert_bool(visual.is_sheathing()).is_true()
	for i in 90:
		visual._process(1.0 / 60.0)
	assert_bool(visual.drawn).is_false()
	creature.free()


func test_draw_clip_moves_the_sword_once_the_hand_is_there() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	var visual := _visual(creature)
	visual.draw()
	assert_bool(visual.is_drawing()).is_true()
	assert_str(String(creature.visual.get_action_clip())).is_equal("sword_draw")
	assert_bool(visual.drawn).is_false()
	visual._process(SWORD.draw_reach_time - 0.02)  # still reaching for the hilt
	assert_bool(visual.drawn).is_false()
	visual._process(0.02)  # reach over
	visual._process(SWORD.draw_grab_time)
	# No animation runs here, so the hand never gets to the hilt: the sword
	# waits, then goes to the hand anyway.
	assert_float(visual.get_hand_to_hilt()).is_greater(WeaponVisualComponent.GRAB_REACH)
	assert_bool(visual.drawn).is_false()
	visual._process(WeaponVisualComponent.MAX_GRAB_WAIT)
	assert_bool(visual.drawn).is_true()
	creature.free()


func test_drawn_sword_holds_the_armed_idle() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	_visual(creature).draw(false)
	for i in 30:
		creature.visual._process(1.0 / 60.0)
	assert_float(creature.visual.get_armed_blend()).is_equal_approx(1.0, 0.001)
	_visual(creature).sheathe(false)
	for i in 30:
		creature.visual._process(1.0 / 60.0)
	assert_float(creature.visual.get_armed_blend()).is_equal_approx(0.0, 0.001)
	creature.free()


## One physics step with the draw/holster button pressed.
func _press_toggle(creature: VoidCreature) -> void:
	creature.controller.toggle_weapon_override = true
	creature._update_actions(1.0 / 60.0)
	creature.controller.toggle_weapon_override = false


func _run(visual: WeaponVisualComponent, seconds: float) -> void:
	for i in int(seconds * 60.0):
		visual._process(1.0 / 60.0)


func _add_brain(creature: VoidCreature) -> void:
	var brain := EntityController.new()
	creature.add_child(brain)
	creature.controller = brain


## Steps the creature's input with the attack button [param held].
func _hold(creature: VoidCreature, held: bool, seconds: float) -> void:
	creature.controller.attack_override = held
	for i in maxi(roundi(seconds * 60.0), 1):
		creature._update_actions(1.0 / 60.0)
		_visual(creature)._process(1.0 / 60.0)


func _armed(sword: bool = true) -> VoidCreature:
	var creature := _spawn()
	_add_brain(creature)
	if sword:
		creature.weapon.equip(SWORD)
	return creature


func test_press_while_holstered_draws_and_does_not_attack() -> void:
	var creature := _armed()
	var attacks := [0]
	creature.attack.attack_started.connect(
		func(_k: WeaponComponent.AttackKind) -> void: attacks[0] += 1
	)
	_hold(creature, true, 0.05)
	assert_bool(_visual(creature).is_drawing()).is_true()
	assert_bool(_visual(creature).drawn).is_false()
	_hold(creature, false, 0.05)
	_hold(creature, true, 0.05)  # a press mid-draw is ignored
	_hold(creature, false, 1.5)
	assert_bool(_visual(creature).drawn).is_true()
	assert_int(attacks[0]).is_equal(0)
	creature.free()


func test_button_held_through_the_draw_does_not_attack() -> void:
	var creature := _armed()
	_hold(creature, true, 2.0)
	assert_bool(_visual(creature).is_ready_to_attack()).is_true()
	assert_bool(creature.attack.is_busy()).is_false()
	_hold(creature, false, 0.05)  # nor on letting go
	assert_bool(creature.attack.is_busy()).is_false()
	creature.free()


func test_next_press_after_the_draw_attacks() -> void:
	var creature := _armed()
	_hold(creature, true, 0.05)
	_hold(creature, false, 1.5)
	_hold(creature, true, 0.05)
	_hold(creature, false, 0.05)
	assert_bool(creature.attack.is_attacking()).is_true()
	creature.free()


func test_press_while_sheathing_is_ignored_then_draws_again() -> void:
	var creature := _armed()
	var visual := _visual(creature)
	visual.draw(false)
	visual.sheathe()
	_hold(creature, true, 0.05)
	assert_bool(visual.is_sheathing()).is_true()
	assert_bool(creature.attack.is_busy()).is_false()
	_hold(creature, true, 2.0)  # held to the end: stays sheathed
	assert_bool(visual.drawn).is_false()
	_hold(creature, false, 0.05)
	_hold(creature, true, 0.05)
	assert_bool(visual.is_drawing()).is_true()
	creature.free()


func test_fists_attack_at_once() -> void:
	var creature := _armed(false)
	_hold(creature, true, 0.05)
	_hold(creature, false, 0.0)
	assert_bool(creature.attack.is_attacking()).is_true()
	creature.free()


func test_toggle_draws_then_sheathes() -> void:
	var creature := _spawn()
	_add_brain(creature)
	creature.weapon.equip(SWORD)
	var visual := _visual(creature)
	_press_toggle(creature)
	assert_bool(visual.is_drawing()).is_true()
	_run(visual, 1.5)
	assert_bool(visual.drawn).is_true()
	_press_toggle(creature)
	assert_bool(visual.is_sheathing()).is_true()
	_run(visual, 1.0)
	assert_bool(visual.drawn).is_false()
	creature.free()


func test_toggle_does_nothing_while_attacking_or_mid_sheathe() -> void:
	var creature := _spawn()
	_add_brain(creature)
	creature.weapon.equip(SWORD)
	var visual := _visual(creature)
	creature.attack.update(true, 0.0)
	creature.attack.update(false, 0.016)
	_press_toggle(creature)
	assert_bool(visual.drawn).is_true()
	assert_bool(visual.is_sheathing()).is_false()
	for i in 120:
		creature.attack.update(false, 1.0 / 60.0)
	_press_toggle(creature)
	_run(visual, 0.3)
	var serial := creature.visual.get_action_serial()
	_press_toggle(creature)
	assert_int(creature.visual.get_action_serial()).is_equal(serial)
	creature.free()


func test_weapon_stays_drawn_after_an_attack_by_default() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	var visual := _visual(creature)
	creature.attack.update(true, 0.0)
	creature.attack.update(false, 0.016)
	assert_bool(visual.drawn).is_true()
	for i in 120:
		creature.attack.update(false, 1.0 / 60.0)
	_run(visual, 10.0)
	assert_bool(visual.drawn).is_true()
	assert_bool(visual.is_sheathing()).is_false()
	creature.free()


func test_toggle_weapon_is_bound_to_r_and_pad_y() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_R
	assert_bool(InputMap.event_is_action(key, &"toggle_weapon")).is_true()
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_Y
	assert_bool(InputMap.event_is_action(button, &"toggle_weapon")).is_true()


func test_player_controller_reads_the_toggle_press() -> void:
	var player := auto_free(PlayerController.new()) as PlayerController
	Input.action_press(&"toggle_weapon")
	var pressed := player.is_toggle_weapon_pressed()
	Input.action_release(&"toggle_weapon")
	assert_bool(pressed).is_true()


func test_unequip_removes_it() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	creature.weapon.unequip()
	assert_int(_visual(creature).get_weapon_nodes().size()).is_equal(0)
	creature.free()
