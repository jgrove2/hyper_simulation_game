extends GdUnitTestSuite
## ParryComponent: windows counted from the press, front arc, heavies,
## fists, recovery, and the shield's press window.

const SWORD := preload("res://items/weapons/generic_sword.tres")
const FISTS := preload("res://items/weapons/fists.tres")
const SHIELD := preload("res://items/shields/wooden_shield.tres")
const VOID := preload("res://entities/void_creature/void_creature.tscn")
const STEP := 1.0 / 60.0

var _root: Node3D
var _parry: ParryComponent
var _weapon: WeaponComponent
var _facing: FacingComponent
var _front: Node3D
var _back: Node3D


func before_test() -> void:
	_root = Node3D.new()
	add_child(_root)
	_weapon = WeaponComponent.new()
	_weapon.unarmed = FISTS
	_weapon.equip(SWORD)
	_facing = FacingComponent.new()
	_parry = ParryComponent.new()
	_parry.weapon = _weapon
	_parry.facing = _facing
	_parry.wielder = _root
	for child: Node in [_weapon, _facing, _parry]:
		_root.add_child(child)
	_facing.face_towards(Vector3.FORWARD)
	_front = Node3D.new()
	_root.add_child(_front)
	_front.global_position = Vector3(0, 0, -1)
	_back = Node3D.new()
	_root.add_child(_back)
	_back.global_position = Vector3(0, 0, 1)


func after_test() -> void:
	_root.free()


func _hit(source: Node, heavy: bool = false) -> HitData:
	var hit := HitData.new()
	hit.amount = 10.0
	hit.source = source
	hit.is_heavy = heavy
	return hit


## Holds the button for [param seconds] (the first step is the press).
func _hold(seconds: float, held: bool = true) -> void:
	_parry.update(held, 0.0)
	var left := seconds
	while left > 0.0001:
		var step := minf(STEP, left)
		_parry.update(held, step)
		left -= step


func test_hit_inside_the_perfect_window_is_a_perfect_parry() -> void:
	_hold(0.05)
	var hit := _hit(_front)
	assert_bool(_parry.try_deflect(hit)).is_true()
	assert_bool(hit.parried).is_true()
	assert_bool(hit.perfect_parry).is_true()
	assert_float(hit.parry_stun_duration).is_equal(SWORD.perfect_parry_stun_duration)


func test_hit_later_in_the_window_is_a_normal_parry() -> void:
	_hold(0.2)
	var hit := _hit(_front)
	assert_bool(_parry.try_deflect(hit)).is_true()
	assert_bool(hit.perfect_parry).is_false()
	assert_float(hit.parry_stun_duration).is_equal(0.0)


func test_hit_after_the_window_is_not_parried_and_recovery_runs() -> void:
	_hold(0.3)
	var hit := _hit(_front)
	assert_bool(_parry.try_deflect(hit)).is_false()
	assert_bool(hit.parried).is_false()
	assert_bool(_parry.is_recovering()).is_true()


func test_hit_from_behind_is_not_parried() -> void:
	_hold(0.05)
	assert_bool(_parry.try_deflect(_hit(_back))).is_false()


func test_sourceless_hit_is_never_parried() -> void:
	_hold(0.05)
	assert_bool(_parry.try_deflect(_hit(null))).is_false()


func test_fists_only_parry_perfectly() -> void:
	_weapon.unequip()
	_hold(0.1)
	assert_bool(_parry.try_deflect(_hit(_front))).is_false()
	_parry.cancel()
	_hold(0.0, false)
	_hold(0.05)
	var hit := _hit(_front)
	assert_bool(_parry.try_deflect(hit)).is_true()
	assert_bool(hit.perfect_parry).is_true()


func test_heavy_is_only_parried_perfectly() -> void:
	_hold(0.2)
	assert_bool(_parry.try_deflect(_hit(_front, true))).is_false()
	_parry.cancel()
	_hold(0.0, false)
	_hold(0.05)
	assert_bool(_parry.try_deflect(_hit(_front, true))).is_true()


func test_press_during_recovery_is_ignored() -> void:
	_hold(0.3)
	assert_bool(_parry.is_recovering()).is_true()
	_hold(STEP, false)
	_hold(STEP)
	assert_bool(_parry.is_window_open()).is_false()
	assert_bool(_parry.try_deflect(_hit(_front))).is_false()


func test_holding_does_not_reopen_the_window() -> void:
	_hold(SWORD.parry_window + SWORD.parry_recovery + 0.2)
	assert_bool(_parry.is_ready()).is_true()
	assert_bool(_parry.try_deflect(_hit(_front))).is_false()
	_hold(STEP, false)
	_hold(STEP)
	assert_bool(_parry.is_window_open()).is_true()


func test_a_parry_skips_recovery() -> void:
	var opened := [0]
	_parry.parry_started.connect(func() -> void: opened[0] += 1)
	_hold(0.2)
	assert_bool(_parry.try_deflect(_hit(_front))).is_true()
	assert_bool(_parry.is_ready()).is_true()
	_hold(STEP, false)
	_hold(STEP)
	assert_bool(_parry.is_window_open()).is_true()
	assert_int(opened[0]).is_equal(2)


func test_press_while_not_allowed_is_lost() -> void:
	_parry.update(true, STEP, false)
	_parry.update(true, STEP, true)
	assert_bool(_parry.is_busy()).is_false()


# --- With a body ---------------------------------------------------------------


func _spawn_with_shield() -> VoidCreature:
	var creature: VoidCreature = auto_free(VOID.instantiate())
	add_child(creature)
	creature.set_physics_process(false)
	var brain: EntityController = auto_free(EntityController.new())
	creature.add_child(brain)
	creature.controller = brain
	creature.weapon.equip(SWORD)
	creature.off_hand.equip(SHIELD)
	creature.weapon_visual.draw(false)
	return creature


func _shield_hit(creature: VoidCreature) -> HitData:
	var source: Node3D = auto_free(Node3D.new())
	add_child(source)
	source.global_position = creature.global_position + creature.facing.aim_vector
	var hit := HitData.new()
	hit.amount = 10.0
	hit.source = source
	creature.hurtbox.receive_hit(hit)
	return hit


func _hold_block(creature: VoidCreature, seconds: float) -> void:
	creature.controller.block_override = true
	creature._update_actions(0.0)
	for i in int(round(seconds / STEP)):
		creature._update_actions(STEP)


func test_shield_press_just_before_the_hit_parries() -> void:
	var creature := _spawn_with_shield()
	_hold_block(creature, 0.05)
	var hit := _shield_hit(creature)
	assert_bool(hit.parried).is_true()
	assert_bool(hit.perfect_parry).is_true()
	assert_bool(hit.blocked).is_false()
	assert_float(creature.health.current_health).is_equal(creature.health.max_health)
	assert_float(creature.stamina.current_stamina).is_equal(creature.stamina.max_stamina)


func test_shield_held_long_blocks() -> void:
	var creature := _spawn_with_shield()
	_hold_block(creature, 0.5)
	var hit := _shield_hit(creature)
	assert_bool(hit.parried).is_false()
	assert_bool(hit.blocked).is_true()
	assert_float(creature.health.current_health).is_equal_approx(
		creature.health.max_health - 3.0, 0.001
	)


func test_parry_press_raises_the_guard_and_holds_it_through_the_window() -> void:
	var creature := _spawn_with_shield()
	creature.off_hand.unequip()
	var animator := creature.get_node("CombatAnimator") as CombatAnimator
	_hold_block(creature, 0.0)
	assert_str(String(creature.visual.get_action_clip())).is_equal("sword_block")
	assert_bool(animator.is_parry_guard_playing()).is_true()
	_hold_block(creature, SWORD.parry_window + 0.05)
	assert_bool(creature.parry.is_recovering()).is_true()
	assert_str(String(creature.visual.get_action_clip())).is_equal("")


func test_shield_press_keeps_the_shield_guard_pose() -> void:
	var creature := _spawn_with_shield()
	_hold_block(creature, 0.0)
	assert_bool(creature.parry.is_window_open()).is_true()
	assert_str(String(creature.visual.get_action_clip())).is_equal("shield_block_idle")


func test_no_attack_during_the_window_or_its_recovery() -> void:
	var creature := _spawn_with_shield()
	creature.off_hand.unequip()
	_hold_block(creature, 0.1)
	creature.controller.block_override = false
	creature.controller.attack_override = true
	for i in 5:
		creature._update_actions(STEP)
	assert_bool(creature.attack.is_busy()).is_false()
	# Still held once the recovery is over: it has to be pressed again.
	for i in int((SWORD.parry_window + SWORD.parry_recovery) / STEP):
		creature._update_actions(STEP)
	assert_bool(creature.parry.is_ready()).is_true()
	assert_bool(creature.attack.is_busy()).is_false()
	creature.controller.attack_override = false
	creature._update_actions(STEP)
	creature.controller.attack_override = true
	creature._update_actions(STEP)
	assert_bool(creature.attack.is_busy()).is_true()


func test_stun_shows_the_stagger_until_it_ends() -> void:
	var creature := _spawn_with_shield()
	var animator := creature.get_node("CombatAnimator") as CombatAnimator
	creature.stun.stun(1.0)
	assert_str(String(creature.visual.get_action_clip())).is_equal("hit_knockback")
	assert_bool(animator.is_stagger_playing()).is_true()
	assert_bool((creature.get_node("StunIndicator") as Node3D).visible).is_true()
	creature.stun.tick(1.1)
	assert_str(String(creature.visual.get_action_clip())).is_equal("")
	assert_bool((creature.get_node("StunIndicator") as Node3D).visible).is_false()
