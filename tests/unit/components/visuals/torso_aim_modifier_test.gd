extends GdUnitTestSuite
## Actions turn the chest to the aim (plus part of their own turn) whatever
## the locomotion's hips do; the armed idle and actions blend by body region.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const DAGGER := preload("res://items/weapons/generic_dagger.tres")


func _spawn() -> VoidCreature:
	var creature := VOID.instantiate() as VoidCreature
	add_child(creature)
	return creature


func _torso(creature: VoidCreature) -> TorsoAimModifier:
	return (
		creature.visual.get_model().find_children("*", "TorsoAimModifier", true, false)[0]
		as TorsoAimModifier
	)


func test_each_model_copy_has_a_torso_modifier_before_the_fists() -> void:
	var creature := _spawn()
	for copy in creature.visual.get_model_copies():
		var skeleton := (
			(copy[0] as Node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		)
		var torso := skeleton.find_children("*", "TorsoAimModifier", false, false)
		assert_int(torso.size()).is_equal(1)
		var fists := skeleton.find_children("*", "FistModifier", false, false)[0] as Node
		assert_int((torso[0] as Node).get_index()).is_less(fists.get_index())
	creature.free()


func test_clip_yaws_add_up_the_spine() -> void:
	var clip := Animation.new()
	for bone in ["Hips", "Spine", "Chest", "UpperChest", "Head"]:
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath("%GeneralSkeleton:" + bone))
		clip.rotation_track_insert_key(track, 0.0, Quaternion(Vector3.UP, 0.1))
	var yaws := PixelModel.get_clip_yaws(clip, 0.0)
	assert_float(yaws.x).is_equal_approx(0.4, 0.001)
	assert_float(yaws.y).is_equal_approx(0.5, 0.001)


func test_turns_the_chest_and_head_to_the_yaws() -> void:
	var creature := _spawn()
	var torso := _torso(creature)
	var skeleton := torso.get_skeleton()
	var seen := [INF, INF]
	skeleton.skeleton_updated.connect(
		func() -> void:
			seen[0] = TorsoAimModifier.get_yaw(skeleton, TorsoAimModifier.SPINE)
			seen[1] = TorsoAimModifier.get_yaw(skeleton, TorsoAimModifier.NECK)
	)
	creature.visual.set_process(false)
	torso.chest_yaw = 0.5
	torso.head_yaw = -0.3
	torso.weight = 1.0
	await await_idle_frame()
	await await_idle_frame()
	assert_float(seen[0]).is_equal_approx(0.5, 0.02)
	assert_float(seen[1]).is_equal_approx(-0.3, 0.02)
	creature.free()


func test_weight_follows_the_action_and_drops_when_it_ends() -> void:
	var creature := _spawn()
	var model := creature.visual
	model.play_action(&"hit_light", 0.0, 1.0, false, 0.1, 0.2)
	for i in 12:
		model._process(1.0 / 60.0)
	assert_float(model.get_action_blend()).is_equal(1.0)
	assert_float(_torso(creature).weight).is_equal(1.0)
	model.stop_action()
	for i in 15:
		model._process(1.0 / 60.0)
	assert_float(model.get_action_blend()).is_equal(0.0)
	assert_float(_torso(creature).weight).is_equal(0.0)
	creature.free()


func test_armed_idle_holds_the_upper_arm_partly() -> void:
	var creature := _spawn()
	# The dagger has no whole-body armed set: its arm layer holds it.
	creature.weapon.equip(DAGGER)
	creature.weapon_visual.draw(false)
	for i in 30:
		creature.visual._process(1.0 / 60.0)
	var tree := creature.visual.get_locomotion_trees()[0]
	assert_float(tree.get(&"parameters/armed/blend_amount")).is_equal(1.0)
	assert_float(tree.get(&"parameters/armed_upper/blend_amount")).is_equal(
		creature.visual.armed_upper_arm_weight
	)
	creature.free()


func test_drawn_sword_plays_the_whole_body_armed_set() -> void:
	var creature := _spawn()
	creature.weapon.equip(SWORD)
	creature.weapon_visual.draw(false)
	for i in 40:
		creature.visual._process(1.0 / 60.0)
	var tree := creature.visual.get_locomotion_trees()[0]
	# The sword jog and idle hold the blade: the arm layer gives way.
	for move in ["move", "legs_move", "spine_move"]:
		assert_float(tree.get("parameters/%s_mix/blend_amount" % move)).is_equal(1.0)
	assert_float(tree.get(&"parameters/armed/blend_amount")).is_equal(0.0)
	creature.free()


func test_combat_stance_decays_back_to_at_ease() -> void:
	var creature := _spawn()
	var model := creature.visual
	model.combat_stance_time = 0.5
	model.combat_stance_blend_time = 0.1
	model.notify_combat()
	for i in 12:
		model._process(1.0 / 60.0)
	assert_float(model.combat_stance).is_equal(1.0)
	var tree := model.get_locomotion_trees()[0]
	assert_float(tree.get(&"parameters/move_stance/blend_amount")).is_equal(1.0)
	for i in 45:
		model._process(1.0 / 60.0)
	assert_float(model.combat_stance).is_equal(0.0)
	creature.free()


func test_actions_leave_part_of_the_spine_to_the_locomotion() -> void:
	var creature := _spawn()
	var root := creature.visual.get_locomotion_trees()[0].tree_root as AnimationNodeBlendTree
	var spine := root.get_node(&"spine") as AnimationNodeBlend2
	var filtered := []
	for bone in ["Spine", "Chest", "UpperChest", "Neck", "RightUpperArm", "Hips"]:
		if spine.is_path_filtered(NodePath("%GeneralSkeleton:" + bone)):
			filtered.append(bone)
	assert_array(filtered).contains_exactly(["Spine", "Chest", "UpperChest"])
	var arm := root.get_node(&"armed_upper") as AnimationNodeBlend2
	assert_bool(arm.is_path_filtered(NodePath("%GeneralSkeleton:RightUpperArm"))).is_true()
	assert_bool(arm.is_path_filtered(NodePath("%GeneralSkeleton:RightHand"))).is_false()
	creature.free()
