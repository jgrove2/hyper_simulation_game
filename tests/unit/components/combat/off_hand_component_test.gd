extends GdUnitTestSuite
## Shields: shown on the back or the left arm, and blocking.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const SPEAR := preload("res://items/weapons/generic_spear.tres")
const HALBERD := preload("res://items/weapons/generic_halberd.tres")
const SHIELD := preload("res://items/shields/wooden_shield.tres")


func _spawn(shield: bool = true) -> VoidCreature:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	creature.set_physics_process(false)
	var brain := EntityController.new()
	creature.add_child(brain)
	creature.controller = brain
	creature.weapon.equip(SWORD)
	if shield:
		creature.off_hand.equip(SHIELD)
	return creature


func _shield_bones(creature: VoidCreature) -> Array[String]:
	var bones: Array[String] = []
	for node in (
		(creature.get_node("ShieldVisualComponent") as ShieldVisualComponent).get_shield_nodes()
	):
		bones.append(String((node.get_parent() as BoneAttachment3D).bone_name))
	return bones


func _block(creature: VoidCreature, held: bool = true) -> void:
	creature.controller.block_override = held
	creature._update_actions(1.0 / 60.0)


## Raises the shield and keeps it up past the parry window the press opens
## (inside it, hits are parried rather than blocked).
func _raise_guard(creature: VoidCreature, seconds: float = 0.5) -> void:
	for i in int(ceil(seconds * 60.0)):
		_block(creature)


## Damage a 10 point hit does, coming from in front or from behind.
func _hit(creature: VoidCreature, front: bool) -> float:
	var source := auto_free(Node3D.new()) as Node3D
	add_child(source)
	source.global_position = (
		creature.global_position + creature.facing.aim_vector * (1.0 if front else -1.0)
	)
	var hit := HitData.new()
	hit.amount = 10.0
	hit.source = source
	return creature.hurtbox.receive_hit(hit)


func test_shield_moves_between_back_and_left_hand_in_both_copies() -> void:
	var creature := _spawn()
	assert_array(_shield_bones(creature)).contains_exactly(["UpperChest", "UpperChest"])
	creature.weapon_visual.draw(false)
	assert_array(_shield_bones(creature)).contains_exactly(["LeftHand", "LeftHand"])
	creature.weapon_visual.sheathe(false)
	assert_array(_shield_bones(creature)).contains_exactly(["UpperChest", "UpperChest"])
	creature.off_hand.unequip()
	assert_array(_shield_bones(creature)).is_empty()
	creature.free()


func test_rebuilding_the_model_keeps_the_shield() -> void:
	var creature := _spawn()
	creature.weapon_visual.draw(false)
	creature.visual.model_scene = creature.visual.model_scene
	assert_array(_shield_bones(creature)).contains_exactly(["LeftHand", "LeftHand"])
	creature.free()


func test_spear_can_block_and_halberd_returns_the_shield_to_inventory() -> void:
	var creature := _spawn()
	var inventory := InventoryComponent.new()
	creature.add_child(inventory)
	var equipment := EquipmentComponent.new()
	equipment.inventory = inventory
	equipment.weapon = creature.weapon
	equipment.off_hand = creature.off_hand
	creature.add_child(equipment)
	creature.weapon.equip(SPEAR)
	creature.weapon_visual.draw(false)
	_raise_guard(creature)
	assert_bool(creature.off_hand.blocking).is_true()
	assert_array(_shield_bones(creature)).contains_exactly(["LeftHand", "LeftHand"])

	creature.weapon.equip(HALBERD)
	creature.weapon_visual.draw(false)
	_block(creature)
	assert_bool(creature.off_hand.blocking).is_false()
	assert_array(_shield_bones(creature)).is_empty()
	assert_object(creature.off_hand.shield).is_null()
	assert_int(inventory.count_of(SHIELD)).is_equal(1)

	creature.weapon.equip(SPEAR)
	equipment.equip(SHIELD)
	creature.weapon_visual.draw(false)
	_raise_guard(creature)
	assert_bool(creature.off_hand.blocking).is_true()
	assert_array(_shield_bones(creature)).contains_exactly(["LeftHand", "LeftHand"])
	creature.free()


func test_block_reduces_damage_from_the_front_and_spends_stamina() -> void:
	var creature := _spawn()
	creature.weapon_visual.draw(false)
	_raise_guard(creature)
	assert_bool(creature.off_hand.blocking).is_true()
	assert_float(_hit(creature, true)).is_equal_approx(3.0, 0.001)
	assert_float(creature.stamina.current_stamina).is_equal_approx(
		creature.stamina.max_stamina - 7.0, 0.001
	)
	creature.free()


func test_block_does_nothing_from_behind() -> void:
	var creature := _spawn()
	creature.weapon_visual.draw(false)
	_raise_guard(creature)
	assert_float(_hit(creature, false)).is_equal_approx(10.0, 0.001)
	assert_float(creature.stamina.current_stamina).is_equal(creature.stamina.max_stamina)
	creature.free()


func test_damage_stamina_cannot_pay_for_gets_through() -> void:
	var creature := _spawn()
	creature.weapon_visual.draw(false)
	_raise_guard(creature)
	creature.stamina.current_stamina = 3.5
	assert_float(_hit(creature, true)).is_equal_approx(6.5, 0.001)
	_block(creature)
	assert_bool(creature.off_hand.blocking).is_false()  # exhausted
	creature.free()


func test_block_is_ignored_without_a_shield_or_while_sheathed() -> void:
	var bare := _spawn(false)
	bare.weapon_visual.draw(false)
	# Held past the parry window the press opens.
	_raise_guard(bare)
	assert_bool(bare.off_hand.blocking).is_false()
	assert_float(_hit(bare, true)).is_equal_approx(10.0, 0.001)
	bare.free()
	var sheathed := _spawn()
	_block(sheathed)
	assert_bool(sheathed.off_hand.blocking).is_false()
	sheathed.free()


func test_blocking_holds_the_guard_slows_and_ends_with_the_button() -> void:
	var creature := _spawn()
	creature.weapon_visual.draw(false)
	var speed := creature.movement.get_max_speed()
	_block(creature)
	assert_str(String(creature.visual.get_action_clip())).is_equal("shield_brace")
	assert_float(creature.movement.get_max_speed()).is_equal_approx(
		speed * SHIELD.move_multiplier, 0.001
	)
	_block(creature, false)
	assert_str(String(creature.visual.get_action_clip())).is_equal("")
	assert_float(creature.movement.get_max_speed()).is_equal_approx(speed, 0.001)
	creature.free()


func test_attacking_drops_the_block() -> void:
	var creature := _spawn()
	creature.weapon_visual.draw(false)
	# Past the parry window and its recovery (no attacking during those).
	_raise_guard(creature, SWORD.parry_window + SWORD.parry_recovery + 0.1)
	creature.controller.attack_override = true
	_block(creature)
	assert_bool(creature.off_hand.blocking).is_false()
	creature.free()


func test_blocked_hit_flinches_then_guards_again() -> void:
	var creature := _spawn()
	creature.weapon_visual.draw(false)
	_raise_guard(creature)
	var step := 1.0 / 60.0
	for i in 30:
		creature.visual._process(step)
	var skeleton := creature.visual.get_simulation_skeleton()
	var hand := skeleton.find_bone("LeftHand")
	var guard_height := skeleton.get_bone_global_pose(hand).origin.y
	_hit(creature, true)
	assert_str(String(creature.visual.get_action_clip())).is_equal("shield_brace_impact")
	var shield_visual := creature.get_node("ShieldVisualComponent") as ShieldVisualComponent
	var lowest := guard_height
	for i in 36:
		shield_visual._process(step)
		creature.visual._process(step)
		lowest = minf(lowest, skeleton.get_bone_global_pose(hand).origin.y)
	assert_str(String(creature.visual.get_action_clip())).is_equal("shield_brace")
	assert_float(lowest).is_greater(guard_height - 0.15)
	creature.free()


func test_death_ends_the_block() -> void:
	var creature := _spawn()
	creature.weapon_visual.draw(false)
	_block(creature)
	creature.health.take_damage(99999.0)
	assert_bool(creature.off_hand.blocking).is_false()
	creature.free()


func test_block_is_bound_to_right_mouse_and_l1() -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_RIGHT
	assert_bool(InputMap.event_is_action(mouse, &"block")).is_true()
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_LEFT_SHOULDER
	assert_bool(InputMap.event_is_action(button, &"block")).is_true()
	var player := auto_free(PlayerController.new()) as PlayerController
	Input.action_press(&"block")
	var held := player.is_block_held()
	Input.action_release(&"block")
	assert_bool(held).is_true()


func test_block_needs_a_drawn_weapon_even_with_a_shield() -> void:
	var creature := _spawn()
	creature.weapon.unequip()  # fists: always ready to attack, never drawn
	_block(creature)
	assert_bool(creature.off_hand.blocking).is_false()
	creature.free()


func test_a_block_that_empties_stamina_breaks_the_guard() -> void:
	var creature := _spawn()
	creature.weapon_visual.draw(false)
	_raise_guard(creature)
	var broken: Array = []
	creature.off_hand.guard_broken.connect(func(hit: HitData) -> void: broken.append(hit))
	creature.stamina.current_stamina = 5.0
	_hit(creature, true)
	assert_int(broken.size()).is_equal(1)
	assert_bool(creature.off_hand.blocking).is_false()
	assert_bool(creature.is_stunned()).is_true()
	assert_float(creature.stun.time_left).is_equal_approx(SHIELD.guard_break_stun, 0.0001)
	# The heavy flinch leads into the stagger.
	assert_str(String(creature.visual.get_action_clip())).is_equal("hit_heavy")


func test_a_block_that_leaves_stamina_keeps_the_guard() -> void:
	var creature := _spawn()
	creature.weapon_visual.draw(false)
	_raise_guard(creature)
	_hit(creature, true)
	assert_bool(creature.off_hand.blocking).is_true()
	assert_bool(creature.is_stunned()).is_false()


func test_the_raised_shield_is_a_guard_blades_can_strike() -> void:
	var creature: VoidCreature = auto_free(_spawn())
	creature.weapon_visual.draw(false)
	var visual := creature.get_node("ShieldVisualComponent") as ShieldVisualComponent
	var guard := visual.get_guard()
	assert_object(guard).is_not_null()
	assert_object(guard.hurtbox).is_same(creature.hurtbox)
	# Only on the copy in the game world, following the shield.
	var guards := creature.find_children("*", "ShieldGuard", true, false)
	assert_int(guards.size()).is_equal(1)
	assert_bool(guard.is_raised()).is_false()
	_raise_guard(creature)
	assert_bool(guard.is_raised()).is_true()
	_block(creature, false)
	assert_bool(guard.is_raised()).is_false()


func test_a_tracked_blow_is_blocked_only_on_the_shield() -> void:
	var creature: VoidCreature = auto_free(_spawn())
	creature.weapon_visual.draw(false)
	_raise_guard(creature)
	var hit := HitData.new()
	hit.amount = 10.0
	hit.source = creature  # an arc check would call any source blocked or not
	hit.has_contact = true
	hit.struck_shield = false
	assert_bool(creature.off_hand.is_blocked(hit)).is_false()
	hit.struck_shield = true
	assert_bool(creature.off_hand.is_blocked(hit)).is_true()
	_block(creature, false)
	assert_bool(creature.off_hand.is_blocked(hit)).is_false()
