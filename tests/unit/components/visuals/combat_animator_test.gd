extends GdUnitTestSuite
## Attack and hit clips on a void creature, timed to the attack phases,
## including the dagger thrust (dagger_stab with its grip turn).

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const FISTS := preload("res://items/weapons/fists.tres")
const DAGGER := preload("res://items/weapons/generic_dagger.tres")
const BUILD_UAL2 := preload("res://tools/godot/build_ual2_clips.gd")

var _holding := false


func _spawn() -> VoidCreature:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	return creature


func _animator(creature: VoidCreature) -> CombatAnimator:
	return creature.get_node("CombatAnimator") as CombatAnimator


func _tap(creature: VoidCreature) -> void:
	creature.attack.update(true, 0.0)
	creature.attack.update(false, 0.016)


## Advances attack, animator and model together.
func _step(creature: VoidCreature, seconds: float) -> void:
	var frames := int(round(seconds * 60.0))
	for i in frames:
		creature.attack.update(_holding, 1.0 / 60.0)
		_animator(creature)._process(1.0 / 60.0)
		creature.visual._process(1.0 / 60.0)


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


func test_combat_clips_are_loaded() -> void:
	var creature := _spawn()
	for clip in [
		"sword_draw",
		"sword_sheathe",
		"sword_idle",
		"sword_light_a",
		"sword_light_b",
		"swipe_left_to_right",
		"swipe_right_to_left",
		"thrust",
		"sword_heavy",
		"sword_swing_a",
		"sword_swing_b",
		"sword_swing_c",
		"sword_overhead",
		"shield_guard",
		"dual_slash",
		"dual_rising",
		"dual_cross",
		"fist_hook",
		"fist_hook_left",
		"fist_bash",
		"sword_shield_heavy",
		"shield_impact",
		"stun_wobble",
		"hook_punch",
		"hook_punch_left",
		"hit_light",
		"hit_heavy",
		"sword_heavy_chop",
		"shield_brace",
		"shield_brace_impact",
		"hook_right",
		"hook_left",
		"fists_guard",
		"sword_draw_reversed"
	]:
		(
			assert_bool(creature.visual.has_action(StringName(clip)))
			. override_failure_message(clip)
			. is_true()
		)
	creature.free()


func test_fist_punches_alternate_left_then_right_jab() -> void:
	var creature := _spawn()
	_tap(creature)
	assert_str(String(creature.visual.get_action_clip())).is_equal("jab_left")
	_step(creature, 0.7)
	_tap(creature)
	assert_str(String(creature.visual.get_action_clip())).is_equal("jab_right")
	creature.free()


func test_bare_hands_stay_clenched_through_a_fight_then_relax() -> void:
	var creature := _spawn()
	creature.visual.combat_stance_time = 0.5
	_tap(creature)
	_step(creature, 0.3)
	assert_float(creature.visual.get_fist(&"Left")).is_equal(1.0)
	assert_float(creature.visual.get_fist(&"Right")).is_equal(1.0)
	# Combat stance (a hit, a swing) keeps them closed after the swing...
	creature.visual.notify_combat()
	_step(creature, 0.5)
	assert_float(creature.visual.get_fist(&"Left")).is_equal(1.0)
	# ...and they open when it runs out.
	_step(creature, 2.0)
	assert_float(creature.visual.get_fist(&"Left")).is_less(0.5)
	creature.free()


func test_sword_swings_close_the_free_hand_but_a_shield_keeps_its_own() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	(creature.get_node("WeaponVisualComponent") as WeaponVisualComponent).draw(false)
	_step(creature, 0.5)
	assert_float(creature.visual.get_fist(&"Left")).is_less(0.5)
	_tap(creature)
	_step(creature, 0.3)
	assert_float(creature.visual.get_fist(&"Left")).is_equal(1.0)
	creature.free()


func test_bare_heavies_take_turns_right_hook_then_left() -> void:
	var creature := _spawn()
	var seen: Array[String] = []
	for i in 3:
		_holding = true
		creature.attack.update(true, 0.0)
		_step(creature, 0.25)  # past the hold threshold -> heavy
		seen.append(String(creature.visual.get_action_clip()))
		_holding = false
		_step(creature, 1.5)
	assert_array(seen).contains_exactly(["hook_right", "hook_left", "hook_right"])
	creature.free()


func test_bare_heavies_release_from_the_current_pose_and_hit_on_contact() -> void:
	var creature := _spawn()
	var struck_at: Array[float] = []
	creature.attack.struck.connect(
		func(_kind, _targets) -> void: struck_at.append(creature.visual.get_action_time())
	)
	for hold_duration: float in [0.27, 0.8]:
		struck_at.clear()
		_holding = true
		creature.attack.update(true, 0.0)
		_step(creature, hold_duration)
		var before_release := creature.visual.get_action_time()
		var animation := _animator(creature).current
		_holding = false
		_step(creature, 1.0 / 60.0)
		assert_array(struck_at).is_empty()
		assert_float(creature.visual.get_action_time() - before_release).is_between(0.0, 0.07)
		_step(creature, FISTS.heavy_release_time + 1.0 / 60.0)
		assert_array(struck_at).has_size(1)
		if not struck_at.is_empty():
			assert_float(struck_at[0]).is_equal_approx(animation.contact_time, 0.02)
		_step(creature, 0.6)
	creature.free()


func test_fist_attacks_have_their_clips() -> void:
	var clips: Array[AttackAnimation] = []
	clips.assign(FISTS.light_attacks)
	clips.append(FISTS.heavy_attack)
	clips.append(FISTS.heavy_attack_alt)
	var library := (
		load("res://assets/characters/void_creature/animations/combat.tres") as AnimationLibrary
	)
	for anim in clips:
		var clip := library.get_animation(anim.clip)
		assert_object(clip).override_failure_message(String(anim.clip)).is_not_null()
		# Hand built (strikes/): the jabs and the hooks.
		assert_str(clip.resource_path).contains("/strikes/")
		assert_float(anim.contact_time).is_greater(anim.start_time)
		assert_float(anim.end_time).is_greater(anim.contact_time)
		assert_float(anim.end_time).is_less_equal(clip.length)
		assert_float(anim.spine_weight).is_equal(1.0)
	assert_float(CombatAnimator.get_hold_time(FISTS.heavy_attack)).is_less(
		FISTS.heavy_attack.contact_time
	)


func test_light_punch_reaches_contact_on_the_strike() -> void:
	var creature := _spawn()
	var anim: AttackAnimation = FISTS.light_attacks[0]
	var struck_at := [-1.0]
	creature.attack.struck.connect(
		func(_k, _t) -> void: struck_at[0] = creature.visual.get_action_time()
	)
	_tap(creature)
	_step(creature, FISTS.light_strike_time + 0.05)
	assert_float(struck_at[0]).is_equal_approx(anim.contact_time, 0.06)
	creature.free()


func test_punch_bends_the_whole_spine_then_gives_it_back() -> void:
	var creature := _spawn()
	var own := creature.visual.action_spine_weight
	_tap(creature)
	_step(creature, 0.3)
	assert_float(creature.visual.action_spine_weight).is_equal(1.0)
	_step(creature, FISTS.light_strike_time + FISTS.light_recovery + 0.6)
	assert_bool(_animator(creature).is_playing()).is_false()
	assert_float(creature.visual.action_spine_weight).is_equal(own)
	creature.free()


func test_sword_strikes_turn_the_whole_spine() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	(creature.get_node("WeaponVisualComponent") as WeaponVisualComponent).draw(false)
	_tap(creature)
	_step(creature, 0.2)
	assert_float(creature.visual.action_spine_weight).is_equal(1.0)
	creature.free()


func test_left_hook_mirrors_the_right() -> void:
	var dir := "res://assets/characters/void_creature/animations/ual2/"
	var right := load(dir + "hook_punch.res") as Animation
	var left := load(dir + "hook_punch_left.res") as Animation
	assert_float(left.length).is_equal(right.length)
	var bone := func(clip: Animation, name: String) -> int:
		for track in clip.get_track_count():
			if (
				clip.track_get_type(track) == Animation.TYPE_ROTATION_3D
				and String(clip.track_get_path(track).get_concatenated_subnames()) == name
			):
				return track
		return -1
	for t in [0.1, 0.29, 0.6]:
		var r: Quaternion = right.rotation_track_interpolate(bone.call(right, "RightUpperArm"), t)
		var l: Quaternion = left.rotation_track_interpolate(bone.call(left, "LeftUpperArm"), t)
		assert_bool(l.is_equal_approx(Quaternion(r.x, -r.y, -r.z, r.w))).is_true()
	# Mirroring twice gives the clip back.
	var twice: Animation = BUILD_UAL2.mirror(left)
	var track: int = bone.call(twice, "RightLowerArm")
	(
		assert_bool(
			twice.rotation_track_interpolate(track, 0.29).is_equal_approx(
				right.rotation_track_interpolate(bone.call(right, "RightLowerArm"), 0.29)
			)
		)
		. is_true()
	)


func test_light_slash_reaches_contact_on_the_strike() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	(creature.get_node("WeaponVisualComponent") as WeaponVisualComponent).draw(false)
	var anim: AttackAnimation = SWORD.light_attacks[0]
	var struck_at := [-1.0]
	creature.attack.struck.connect(
		func(_k, _t) -> void: struck_at[0] = creature.visual.get_action_time()
	)
	_tap(creature)
	assert_str(String(creature.visual.get_action_clip())).is_equal("sword_swing_a")
	_step(creature, SWORD.light_strike_time + 0.05)
	assert_float(struck_at[0]).is_equal_approx(anim.contact_time, 0.06)
	creature.free()


func test_a_shield_on_the_arm_brings_its_own_heavy() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	creature.off_hand.equip(load("res://items/shields/wooden_shield.tres"))
	(creature.get_node("WeaponVisualComponent") as WeaponVisualComponent).draw(false)
	_holding = true
	creature.attack.update(true, 0.0)
	_step(creature, 0.25)  # past the hold threshold -> heavy
	assert_str(String(creature.visual.get_action_clip())).is_equal("sword_shield_heavy")
	_holding = false
	creature.free()


func test_heavy_holds_its_windup_while_charged() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	(creature.get_node("WeaponVisualComponent") as WeaponVisualComponent).draw(false)
	_holding = true
	creature.attack.update(true, 0.0)
	_step(creature, 0.25)  # past the hold threshold -> heavy
	assert_str(String(creature.visual.get_action_clip())).is_equal("sword_heavy_chop")
	_step(creature, SWORD.heavy_charge_time + 0.5)
	var hold := CombatAnimator.get_hold_time(SWORD.heavy_attack)
	assert_float(creature.visual.get_action_time()).is_equal_approx(hold, 0.05)
	assert_float(_animator(creature).get_clip_speed()).is_equal(0.0)
	_holding = false
	creature.free()


func test_sword_light_attacks_play_the_swings_in_order() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	(creature.get_node("WeaponVisualComponent") as WeaponVisualComponent).draw(false)
	_tap(creature)
	assert_str(String(creature.visual.get_action_clip())).is_equal("sword_swing_a")
	_step(creature, SWORD.light_strike_time + SWORD.light_recovery + 0.05)
	_tap(creature)
	assert_str(String(creature.visual.get_action_clip())).is_equal("sword_swing_b")
	creature.free()


func test_hit_plays_a_reaction_when_not_attacking() -> void:
	var creature := _spawn()
	var hit := HitData.new()
	hit.amount = 1.0
	creature.hurtbox.receive_hit(hit)
	assert_str(String(creature.visual.get_action_clip())).is_equal("hit_light")
	creature.free()


func test_light_stabs_with_the_point_forward_at_the_strike() -> void:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	creature.set_physics_process(false)
	var dagger := _dagger()
	creature.weapon.equip(dagger)
	var animator := creature.get_node("CombatAnimator") as CombatAnimator
	var weapon_visual := creature.weapon_visual
	weapon_visual.draw(false)
	var struck := [false]
	creature.attack.struck.connect(
		func(_k: WeaponComponent.AttackKind, _t: Array[HurtboxComponent]) -> void: struck[0] = true
	)
	var held := weapon_visual.get_weapon_nodes()[0].transform
	creature.attack.update(true, 0.0)
	creature.attack.update(false, 0.016)
	assert_str(String(creature.visual.get_action_clip())).is_equal("dagger_stab")
	for i in 60:
		if struck[0]:
			break
		creature.attack.update(false, 1.0 / 60.0)
		animator._process(1.0 / 60.0)
		creature.visual._process(1.0 / 60.0)
		weapon_visual._process(1.0 / 60.0)
	assert_bool(struck[0]).is_true()
	assert_float(creature.visual.get_action_time()).is_equal_approx(
		dagger.light_attacks[0].contact_time, 0.06
	)
	# The grip has fully turned by the strike, and turns back afterwards.
	var turned := held.basis.y.angle_to(weapon_visual.get_weapon_nodes()[0].transform.basis.y)
	assert_float(rad_to_deg(turned)).is_equal_approx(70.0, 1.0)
	for i in 60:
		creature.attack.update(false, 1.0 / 60.0)
		animator._process(1.0 / 60.0)
		creature.visual._process(1.0 / 60.0)
		weapon_visual._process(1.0 / 60.0)
	(
		assert_float(held.basis.y.angle_to(weapon_visual.get_weapon_nodes()[0].transform.basis.y))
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
	var root := creature.visual.get_model()
	for i in 7:
		var time := lerpf(stab.start_time, stab.end_time, i / 6.0)
		for t: float in [time, stab.contact_time]:
			creature.visual.play_action(stab.clip, t, 0.0, false, 0.02, 0.2)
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


## A lone dagger swings like the one-handed sword (the dual-wield cuts are
## kept for a dagger in the off hand).
func test_three_dagger_presses_play_the_sword_swings() -> void:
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
		played.append(String(creature.visual.get_action_clip()))
		for i in 120:
			if not creature.attack.is_busy():
				break
			creature.attack.update(false, 1.0 / 60.0)
			animator._process(1.0 / 60.0)
			creature.visual._process(1.0 / 60.0)
		assert_bool(creature.attack.is_busy()).is_false()
	assert_array(played).contains_exactly(["sword_swing_a", "sword_swing_b", "sword_swing_c"])
	creature.free()


func test_a_blow_lands_at_its_attacks_height() -> void:
	var creature := _spawn()
	var heights: Array = []
	creature.weapon.attack_performed.connect(
		func(_k: WeaponComponent.AttackKind, hit: HitData) -> void: heights.append(hit.height)
	)
	# Fists: the hooks go to the head.
	_tap(creature)
	_step(creature, 0.6)
	assert_array(heights).is_equal([HitData.Height.HIGH])
	# Sword: the swings to the body, the overhead heavy to the head.
	creature.weapon.equip(SWORD)
	_step(creature, 1.0)
	_tap(creature)
	_step(creature, 0.8)
	assert_int(heights.back()).is_equal(HitData.Height.MID)
	creature.free()


func test_active_frames_default_from_strike_start_to_a_third_of_the_follow_through() -> void:
	var anim := AttackAnimation.new()
	anim.start_time = 0.1
	anim.strike_start_time = 0.4
	anim.contact_time = 0.5
	anim.end_time = 0.8
	assert_float(anim.get_active_start()).is_equal_approx(0.4, 0.0001)
	assert_float(anim.get_active_end()).is_equal_approx(0.6, 0.0001)
	anim.active_start_time = 0.3
	anim.active_end_time = 0.7
	assert_float(anim.get_active_start()).is_equal_approx(0.3, 0.0001)
	assert_float(anim.get_active_end()).is_equal_approx(0.7, 0.0001)


func test_the_clip_opens_and_closes_the_weapons_active_frames() -> void:
	var creature: VoidCreature = auto_free(_spawn())
	creature.weapon.known_skills = [&"swords"]
	creature.weapon.equip(SWORD)
	creature.weapon_visual.draw(false)
	creature.hitbox.set_physics_process(false)
	var animator := _animator(creature)
	var anim := SWORD.light_attacks[0]
	var live_at: Array[float] = []
	var was_live := false
	_tap(creature)
	for i in 60:
		_step(creature, 1.0 / 60.0)
		var live := creature.attack.is_live()
		if live != was_live:
			live_at.append(creature.visual.get_action_time())
			was_live = live
	assert_int(live_at.size()).is_equal(2)
	assert_float(live_at[0]).is_between(anim.get_active_start(), anim.contact_time)
	assert_float(live_at[1]).is_greater_equal(anim.get_active_end())
	assert_bool(animator.is_in_active_frames()).is_false()
