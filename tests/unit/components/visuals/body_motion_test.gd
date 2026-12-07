extends GdUnitTestSuite
## Full-body actions (the legs join an action while standing) and the
## procedural body motion (breathing, lean, head lead) on a void's PixelModel.

const VOID := preload("res://entities/void_creature/void_creature.tscn")

const STEP := 1.0 / 60.0


func _spawn() -> VoidCreature:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	# The tests step the model by hand.
	creature.visual.set_process(false)
	return creature


func _run(model: PixelModel, frames: int) -> void:
	for i in frames:
		model._process(STEP)


func _legs_amount(model: PixelModel) -> float:
	return model.get_locomotion_trees()[0].get(&"parameters/legs/blend_amount")


func test_actions_can_move_every_bone_and_the_legs_layer_gives_them_back() -> void:
	var creature := _spawn()
	var root := creature.visual.get_locomotion_trees()[0].tree_root as AnimationNodeBlendTree
	var shot := root.get_node(&"action") as AnimationNodeOneShot
	for bone in ["Hips", "LeftUpperLeg", "RightFoot", "Spine", "RightHand"]:
		assert_bool(shot.is_path_filtered(NodePath("%GeneralSkeleton:" + bone))).is_true()
	var legs := root.get_node(&"legs") as AnimationNodeBlend2
	var filtered := []
	for bone in ["Hips", "LeftUpperLeg", "RightLowerLeg", "LeftFoot", "Spine", "RightHand"]:
		if legs.is_path_filtered(NodePath("%GeneralSkeleton:" + bone)):
			filtered.append(bone)
	assert_array(filtered).contains_exactly(["Hips", "LeftUpperLeg", "RightLowerLeg", "LeftFoot"])
	creature.free()


func test_action_fades_are_eased() -> void:
	var creature := _spawn()
	var root := creature.visual.get_locomotion_trees()[0].tree_root as AnimationNodeBlendTree
	for node: StringName in [&"action", &"action_top"]:
		var shot := root.get_node(node) as AnimationNodeOneShot
		assert_object(shot.fadein_curve).is_not_null()
		assert_object(shot.fadeout_curve).is_not_null()
		# Slow out of the start, slow into the end.
		assert_float(shot.fadein_curve.sample(0.1)).is_less(0.05)
		assert_float(shot.fadein_curve.sample(0.5)).is_equal_approx(0.5, 0.01)
		assert_float(shot.fadein_curve.sample(0.9)).is_greater(0.95)
	creature.free()


func test_a_standing_action_steps_the_legs_in_then_out() -> void:
	var creature := _spawn()
	var model := creature.visual
	model.play_action(&"sword_block", 0.0, 0.0, false, 0.1, 0.2)
	_run(model, 3)
	assert_float(model.body_blend).is_between(0.01, 0.99)
	_run(model, 30)
	assert_float(model.body_blend).is_equal(model.action_body_weight)
	assert_float(_legs_amount(model)).is_equal_approx(0.0, 0.001)
	# The whole spine is the action's too.
	var spine: float = model.get_locomotion_trees()[0].get(&"parameters/spine/blend_amount")
	assert_float(spine).is_equal_approx(0.0, 0.001)
	model.stop_action()
	_run(model, 40)
	assert_float(model.body_blend).is_equal(0.0)
	assert_float(_legs_amount(model)).is_equal_approx(1.0, 0.001)
	creature.free()


func test_moving_keeps_the_jog_legs_under_an_action() -> void:
	var creature := _spawn()
	var model := creature.visual
	model.set_state(&"walk")
	model.move_velocity = model.get_forward() * 2.4
	_run(model, 30)
	model.play_action(&"sword_block", 0.0, 0.0, false, 0.1, 0.2)
	_run(model, 30)
	assert_float(model.get_action_body_target()).is_equal(0.0)
	assert_float(model.body_blend).is_equal(0.0)
	assert_float(_legs_amount(model)).is_equal_approx(1.0, 0.001)
	creature.free()


func test_upper_body_actions_never_move_the_legs() -> void:
	var creature := _spawn()
	var model := creature.visual
	assert_array(model.upper_body_actions).contains([&"hit_knockback"])
	model.play_action(&"hit_knockback", 0.0, 0.0, false, 0.1, 0.2)
	_run(model, 30)
	assert_float(model.body_blend).is_equal(0.0)
	creature.free()


func test_each_model_copy_has_a_body_motion_modifier_before_the_torso_aim() -> void:
	var creature := _spawn()
	for copy in creature.visual.get_model_copies():
		var skeleton := (
			(copy[0] as Node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		)
		var body := skeleton.find_children("*", "BodyMotionModifier", false, false)
		assert_int(body.size()).is_equal(1)
		var torso := skeleton.find_children("*", "TorsoAimModifier", false, false)[0] as Node
		assert_int((body[0] as Node).get_index()).is_less(torso.get_index())
	creature.free()


func test_leans_forward_setting_off_and_back_on_stopping() -> void:
	var creature := _spawn()
	var model := creature.visual
	model.set_state(&"walk")
	var top := 0.0
	for i in 30:
		model.move_velocity = model.get_forward() * minf(i * 0.6, 3.5)
		model._process(STEP)
		top = maxf(top, model.body_lean.x)
	assert_float(top).is_greater(deg_to_rad(3.0))
	assert_float(top).is_less_equal(deg_to_rad(model.max_lean_degrees) + 0.01)
	var bottom := 0.0
	model.move_velocity = Vector3.ZERO
	model.set_state(&"idle")
	for i in 30:
		model._process(STEP)
		bottom = minf(bottom, model.body_lean.x)
	assert_float(bottom).is_less(-deg_to_rad(3.0))
	# And settles.
	_run(model, 240)
	assert_float(absf(model.body_lean.x)).is_less(deg_to_rad(0.3))
	creature.free()


func test_breathing_moves_the_chest_while_standing() -> void:
	var creature := _spawn()
	var model := creature.visual
	var body := (
		model.get_model().find_children("*", "BodyMotionModifier", true, false)[0]
		as BodyMotionModifier
	)
	var seen := {}
	for i in roundi(model.breath_period * 60.0):
		model._process(STEP)
		seen[snappedf(body.breath, 0.25)] = true
	assert_bool(seen.has(1.0) or seen.has(0.75)).is_true()
	assert_bool(seen.has(-1.0) or seen.has(-0.75)).is_true()
	assert_float(body.breath_angle).is_greater(0.0)
	creature.free()


func test_exertion_quickens_the_breath_and_wears_off() -> void:
	var creature := _spawn()
	var model := creature.visual
	model.set_state(&"walk")
	model.move_velocity = model.get_forward() * 2.4
	_run(model, 180)
	assert_float(model.exertion).is_greater(0.8)
	model.move_velocity = Vector3.ZERO
	model.set_state(&"idle")
	_run(model, roundi((model.exertion_recovery + 0.5) * 60.0))
	assert_float(model.exertion).is_equal(0.0)
	creature.free()


func test_no_body_motion_when_dead() -> void:
	var creature := _spawn()
	var model := creature.visual
	model.set_state(&"death")
	_run(model, 5)
	var body := (
		model.get_model().find_children("*", "BodyMotionModifier", true, false)[0]
		as BodyMotionModifier
	)
	assert_float(body.weight).is_equal(0.0)
	creature.free()


func test_an_attack_can_set_its_own_body_weight() -> void:
	var creature := _spawn()
	var model := creature.visual
	model.play_action(&"swipe_left_to_right", 0.0, 0.0, false, 0.1, 0.2)
	model.set_action_body_weight(0.5)
	_run(model, 30)
	assert_float(model.body_blend).is_equal_approx(0.5, 0.001)
	# The next action is back to the model's own weight.
	model.play_action(&"sword_block", 0.0, 0.0, false, 0.1, 0.2)
	_run(model, 30)
	assert_float(model.body_blend).is_equal_approx(model.action_body_weight, 0.001)
	creature.free()


func test_light_sword_strikes_stay_on_their_feet() -> void:
	var sword := load("res://items/weapons/generic_sword.tres") as WeaponData
	var clips := []
	for attack in sword.light_attacks:
		clips.append(attack.clip)
		assert_float(attack.body_weight).is_less_equal(0.5)
	# Terra's three swings (Paragon), legs only half joining: no lunges.
	assert_array(clips).contains_exactly([&"sword_swing_a", &"sword_swing_b", &"sword_swing_c"])


## Bone position (model space) at [param time] of [param clip], rest pose
## elsewhere: only the rotations from the hips down to the foot matter here.
func _foot_height(skeleton: Skeleton3D, clip: Animation, side: String, time: float) -> float:
	skeleton.reset_bone_poses()
	for track in clip.get_track_count():
		var bone := skeleton.find_bone(clip.track_get_path(track).get_concatenated_subnames())
		if bone < 0:
			continue
		match clip.track_get_type(track):
			Animation.TYPE_ROTATION_3D:
				skeleton.set_bone_pose_rotation(bone, clip.rotation_track_interpolate(track, time))
			Animation.TYPE_POSITION_3D:
				skeleton.set_bone_pose_position(bone, clip.position_track_interpolate(track, time))
	return skeleton.get_bone_global_pose(skeleton.find_bone(side + "Foot")).origin.y


func test_jog_steps_are_mirror_images_so_it_does_not_limp() -> void:
	var creature := _spawn()
	var model := creature.visual
	var skeleton := model.get_simulation_skeleton()
	for tree in model.get_locomotion_trees():
		tree.active = false
	for clip_name: StringName in PixelModel.SYMMETRIC_GAITS:
		var clip := model.get_locomotion_trees()[0].get_animation(clip_name)
		var half := clip.length / 2.0
		for i in 8:
			var time := clip.length * i / 8.0
			var left := _foot_height(skeleton, clip, "Left", time)
			var right := _foot_height(skeleton, clip, "Right", fmod(time + half, clip.length))
			assert_float(left).is_equal_approx(right, 0.005)
	creature.free()


func test_mirroring_a_clip_twice_gives_it_back() -> void:
	var clip := Animation.new()
	var track := clip.add_track(Animation.TYPE_ROTATION_3D)
	clip.track_set_path(track, NodePath("%GeneralSkeleton:LeftUpperArm"))
	clip.rotation_track_insert_key(track, 0.0, Quaternion(Vector3(1, 2, 3).normalized(), 0.7))
	var mirrored := PixelModel.mirror_clip(clip)
	assert_str(String(mirrored.track_get_path(0))).is_equal("%GeneralSkeleton:RightUpperArm")
	var back := PixelModel.mirror_clip(mirrored)
	assert_bool(
		(back.track_get_key_value(0, 0) as Quaternion).is_equal_approx(clip.track_get_key_value(0, 0))
	).is_true()


## Runs forward at walk speed for [param frames] and returns the model.
func _run_forward(creature: VoidCreature, frames: int) -> PixelModel:
	var model := creature.visual
	model.set_state(&"walk")
	for i in frames:
		model.move_velocity = model.get_forward() * 3.5
		model._process(STEP)
	return model


func _draw_sword(creature: VoidCreature) -> void:
	creature.weapon.equip(load("res://items/weapons/generic_sword.tres"))
	creature.off_hand.equip(load("res://items/shields/wooden_shield.tres"))
	creature.weapon_visual.draw(false)


func test_armed_run_plays_its_longer_strides_slower() -> void:
	var bare := _spawn()
	var bare_scale := _run_forward(bare, 120).get_locomotion_time_scale()
	var armed := _spawn()
	_draw_sword(armed)
	var model := _run_forward(armed, 120)
	assert_float(model.get_armed_body_weight()).is_equal_approx(1.0, 0.001)
	assert_float(model.get_locomotion_time_scale()).is_equal_approx(
		bare_scale / model.armed_stride_scale, 0.01
	)
	bare.free()
	armed.free()


func test_armed_backpedal_uses_the_drawn_off_hand_item_on_both_model_copies() -> void:
	var creature := _spawn()
	_draw_sword(creature)
	var model := creature.visual
	var trees := model.get_locomotion_trees()
	var shield := &"parameters/shield_backpedal/blend_amount"
	var dual := &"parameters/dual_backpedal/blend_amount"
	model.set_state(&"walk")
	model.move_velocity = -model.get_forward() * 3.5
	_run(model, 60)
	for tree in trees:
		assert_float(tree.get(shield)).is_greater(0.85)
		assert_float(tree.get(dual)).is_equal(0.0)
	creature.off_hand.equip_weapon(load("res://items/weapons/generic_dagger.tres"))
	creature.weapon_visual.draw(false)
	_run(model, 60)
	for tree in trees:
		assert_float(tree.get(dual)).is_greater(0.85)
		assert_float(tree.get(shield)).is_equal(0.0)
	_run_forward(creature, 60)
	for tree in trees:
		assert_float(tree.get(dual)).is_equal(0.0)
	creature.free()


func test_armed_run_leans_forward_and_the_bare_jog_does_not() -> void:
	var bare := _spawn()
	assert_float(absf(_run_forward(bare, 240).body_lean.x)).is_less(deg_to_rad(0.5))
	var armed := _spawn()
	_draw_sword(armed)
	var model := _run_forward(armed, 240)
	assert_float(model.body_lean.x).is_equal_approx(deg_to_rad(model.armed_run_lean_degrees), deg_to_rad(0.5))
	# Standing again, the lean goes.
	model.move_velocity = Vector3.ZERO
	model.set_state(&"idle")
	_run(model, 240)
	assert_float(absf(model.body_lean.x)).is_less(deg_to_rad(0.5))
	bare.free()
	armed.free()
