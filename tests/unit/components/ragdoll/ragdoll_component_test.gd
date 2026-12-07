extends GdUnitTestSuite
## RagdollComponent on real creatures: bones, impulse, settling, BODY mode.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const CREATURE := preload("res://entities/creatures/creature.tscn")
const WOLF := preload("res://entities/creatures/wolf/wolf.tscn")
const DEER := preload("res://entities/creatures/deer/deer.tscn")

var _profile: RagdollProfile = load("res://assets/characters/shared/humanoid_ragdoll.tres")
var _ground: StaticBody3D
var _creature: Creature


func before_test() -> void:
	_ground = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(50, 1, 50)
	shape.shape = box
	shape.position.y = -0.5
	_ground.add_child(shape)
	add_child(_ground)


func after_test() -> void:
	if _creature != null:
		_creature.free()
	_creature = null
	_ground.free()


func _spawn(scene: PackedScene) -> Creature:
	_creature = scene.instantiate() as Creature
	add_child(_creature)
	return _creature


func _hit(source: Node, knockback: float = 1.0, heavy: bool = false) -> HitData:
	var hit := HitData.new()
	hit.amount = 10000.0
	hit.knockback = knockback
	hit.is_heavy = heavy
	hit.source = source
	return hit


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _until_settled(ragdoll: RagdollComponent) -> void:
	# The longest simulation, plus slack.
	for i in 300:
		if ragdoll.is_settled():
			return
		await get_tree().physics_frame


func test_profile_is_a_sensible_humanoid() -> void:
	assert_int(_profile.bones.size()).is_equal(11)
	var mass := 0.0
	for bone in _profile.bones:
		mass += bone.mass
		if String(bone.bone_name).contains("Lower"):
			assert_int(bone.joint).is_equal(RagdollBone.Joint.HINGE)
	assert_float(mass).is_between(40.0, 100.0)


func test_every_void_has_the_humanoid_profile() -> void:
	assert_object(VoidData.new().ragdoll_profile).is_same(_profile)
	assert_object(CreatureData.new().ragdoll_profile).is_null()
	assert_object(_spawn(VOID).ragdoll.profile).is_same(_profile)


func test_nothing_physical_while_alive() -> void:
	var creature := _spawn(VOID)
	assert_bool(creature.ragdoll.is_active()).is_false()
	assert_bool(creature.ragdoll.is_settled()).is_false()
	assert_array(creature.find_children("*", "PhysicalBone3D", true, false)).is_empty()
	assert_array(creature.find_children("*", "RigidBody3D", true, false)).is_empty()


func test_builds_the_profiles_bones_in_the_game_world() -> void:
	var creature := _spawn(VOID)
	var started := [0]
	creature.ragdoll.ragdoll_started.connect(func() -> void: started[0] += 1)
	creature.ragdoll.activate(Vector3.ZERO)
	assert_int(creature.ragdoll.mode).is_equal(RagdollComponent.Mode.BONES)
	assert_int(started[0]).is_equal(1)
	var skeleton := (creature.visual as PixelModel).get_simulation_skeleton()
	var bones := skeleton.find_children("*", "PhysicalBone3D", true, false)
	assert_int(bones.size()).is_equal(_profile.bones.size())
	for i in bones.size():
		var bone := bones[i] as PhysicalBone3D
		assert_str(bone.bone_name).is_equal(String(_profile.bones[i].bone_name))
		assert_float(bone.mass).is_equal_approx(_profile.bones[i].mass, 0.001)
		# Layer 5 "ragdoll", against the world only.
		assert_int(bone.collision_layer).is_equal(1 << 4)
		assert_int(bone.collision_mask).is_equal(1)
		assert_object(bone.get_world_3d()).is_same(creature.get_world_3d())


func test_starts_in_the_pose_it_died_in() -> void:
	var creature := _spawn(VOID)
	await _frames(10)
	var skeleton := (creature.visual as PixelModel).get_simulation_skeleton()
	var hand := skeleton.find_bone("LeftLowerArm")
	var before := skeleton.global_transform * skeleton.get_bone_global_pose(hand)
	creature.ragdoll.activate(Vector3.ZERO)
	for body in creature.ragdoll.get_bodies():
		if (body as PhysicalBone3D).bone_name == "LeftLowerArm":
			var start := (
				body.global_transform * (body as PhysicalBone3D).body_offset.affine_inverse()
			)
			assert_float(start.origin.distance_to(before.origin)).is_less(0.02)
			# Not the rest (T) pose.
			assert_float(start.basis.y.dot(Vector3.DOWN)).is_greater(0.05)


func test_impulse_points_away_from_the_source() -> void:
	var creature := _spawn(VOID)
	var source: Node3D = auto_free(Node3D.new())
	add_child(source)
	source.global_position = Vector3(-2, 3, 0)
	var light := creature.ragdoll.impulse_from_hit(_hit(source, 1.0))
	assert_vector((light * Vector3(1, 0, 1)).normalized()).is_equal_approx(
		Vector3.RIGHT, Vector3.ONE * 0.001
	)
	assert_float(light.y).is_between(0.01, light.x * 0.5)
	assert_float(light.x).is_equal_approx(_profile.impulse_scale, 0.001)
	var heavy := creature.ragdoll.impulse_from_hit(_hit(source, 3.0, true))
	assert_float(heavy.x).is_equal_approx(light.x * 3.0 * _profile.heavy_multiplier, 0.001)


func test_impulse_without_a_source_is_a_small_random_push() -> void:
	var creature := _spawn(VOID)
	for hit in [null, _hit(null, 3.0, true)]:
		var push := creature.ragdoll.impulse_from_hit(hit)
		var flat := Vector2(push.x, push.z).length()
		assert_float(flat).is_equal_approx(
			_profile.impulse_scale * RagdollComponent.SOURCELESS_KNOCKBACK, 0.01
		)


func test_creature_is_thrown_away_from_the_killer_only_by_the_killing_hit() -> void:
	var creature := _spawn(VOID)
	var source: Node3D = auto_free(Node3D.new())
	add_child(source)
	source.global_position = Vector3(0, 0, 1)
	creature.hurtbox.receive_hit(_hit(source, 3.0, true))
	await _frames(30)
	assert_float((creature.visual as PixelModel).get_ragdoll_focus().z).is_less(-0.3)


func test_settles_bakes_the_pose_and_frees_the_bones() -> void:
	var creature := _spawn(VOID)
	var model := creature.visual as PixelModel
	var settled := [0]
	creature.ragdoll.ragdoll_settled.connect(func() -> void: settled[0] += 1)
	creature.ragdoll.activate(Vector3(0, 10, 60))
	await _until_settled(creature.ragdoll)
	assert_int(settled[0]).is_equal(1)
	assert_bool(creature.ragdoll.is_active()).is_false()
	assert_array(creature.find_children("*", "PhysicalBone3D", true, false)).is_empty()
	# (Every Skeleton3D keeps a simulator of its own; ours is called Ragdoll.)
	(
		assert_array(creature.find_children("Ragdoll", "PhysicalBoneSimulator3D", true, false))
		. is_empty()
	)
	# Lying down, on both copies, and it stays that way.
	var head := model.get_simulation_skeleton().find_bone("Head")
	for skeleton: Skeleton3D in [model.get_simulation_skeleton(), model.get_capture_skeleton()]:
		assert_float(skeleton.get_bone_global_pose(head).origin.y).is_less(0.6)
	var lying := model.get_capture_skeleton().get_bone_global_pose(head)
	await _frames(10)
	assert_vector(model.get_capture_skeleton().get_bone_global_pose(head).origin).is_equal_approx(
		lying.origin, Vector3.ONE * 0.001
	)


func test_knees_and_elbows_only_bend_their_way() -> void:
	var creature := _spawn(VOID)
	var skeleton := (creature.visual as PixelModel).get_simulation_skeleton()
	creature.ragdoll.activate(Vector3(30, 20, 60))
	await _until_settled(creature.ragdoll)
	for source in _profile.bones:
		if source.joint != RagdollBone.Joint.HINGE:
			continue
		var bone := skeleton.find_bone(source.bone_name)
		var rest := skeleton.get_bone_rest(bone).basis
		var turned := rest.inverse() * Basis(skeleton.get_bone_pose_rotation(bone))
		var flex := RagdollComponent.hinge_angle(
			source, skeleton.get_bone_global_rest(bone).basis, turned
		)
		assert_float(flex).is_between(source.hinge_lower - 20.0, source.hinge_upper + 20.0)


func test_stops_at_the_profiles_time_limit() -> void:
	var creature := _spawn(VOID)
	creature.ragdoll.profile = _profile.duplicate()
	creature.ragdoll.profile.max_simulation_time = 0.1
	creature.ragdoll.activate(Vector3.ZERO)
	await _frames(12)
	assert_bool(creature.ragdoll.is_settled()).is_true()


func test_body_mode_tumbles_a_model_without_a_profile() -> void:
	var creature := _spawn(WOLF)
	var model := creature.visual as PixelModel
	creature.ragdoll.profile = null
	creature.ragdoll.activate(Vector3(120, 30, 0))
	assert_int(creature.ragdoll.mode).is_equal(RagdollComponent.Mode.BODY)
	assert_int(creature.ragdoll.get_bodies().size()).is_equal(1)
	var body := creature.ragdoll.get_bodies()[0] as RigidBody3D
	assert_int(body.collision_layer).is_equal(1 << 4)
	assert_int(body.collision_mask).is_equal(1)
	await _until_settled(creature.ragdoll)
	assert_array(creature.find_children("*", "RigidBody3D", true, false)).is_empty()
	await get_tree().process_frame
	assert_float(model.get_ragdoll_focus().x).is_greater(0.2)
	# On its side, in the drawn copy as in the world.
	for path in ["Capture/Pivot/Fall", "ShadowPivot/Fall"]:
		assert_float(absf((model.get_node(path) as Node3D).global_basis.y.y)).is_less(0.3)


func test_animals_have_their_own_jointed_profiles() -> void:
	for scene: PackedScene in [WOLF, DEER]:
		var creature := scene.instantiate() as Creature
		add_child(creature)
		var profile := creature.ragdoll.profile
		assert_object(profile).is_not_null()
		assert_object(profile).is_not_same(_profile)
		var skeleton := (creature.visual as PixelModel).get_simulation_skeleton()
		var mass := 0.0
		for bone in profile.bones:
			assert_int(skeleton.find_bone(bone.bone_name)).is_greater_equal(0)
			mass += bone.mass
		assert_float(mass).is_between(30.0, 120.0)
		# The torso first: it takes the push.
		assert_str(String(profile.bones[0].bone_name)).is_equal("Back")
		creature.free()


func test_animals_fall_limp_and_keep_their_size() -> void:
	for scene: PackedScene in [WOLF, DEER]:
		var creature := _spawn(scene)
		var model := creature.visual as PixelModel
		var skeleton := model.get_simulation_skeleton()
		await _frames(5)
		var source: Node3D = auto_free(Node3D.new())
		add_child(source)
		source.global_position = Vector3(-1, 0, 0)
		creature.hurtbox.receive_hit(_hit(source, 2.0))
		assert_int(creature.ragdoll.mode).is_equal(RagdollComponent.Mode.BONES)
		assert_int(creature.ragdoll.get_bodies().size()).is_equal(
			creature.ragdoll.profile.bones.size()
		)
		# Bodies start where their bones are (the armature is scaled 32x, the
		# bodies are not).
		for body in creature.ragdoll.get_bodies():
			var bone := body as PhysicalBone3D
			assert_vector(bone.global_basis.get_scale()).is_equal_approx(
				Vector3.ONE, Vector3.ONE * 0.01
			)
		await _until_settled(creature.ragdoll)
		var head := skeleton.find_bone("Head")
		var head_pose := skeleton.global_transform * skeleton.get_bone_global_pose(head)
		assert_float(head_pose.origin.y).is_less(0.35)
		assert_float(model.get_ragdoll_focus().x).is_greater(0.1)
		# The bones moved by physics keep the armature's scale, so the mesh
		# is not shrunk onto its bones.
		for bone in creature.ragdoll.profile.bones:
			var pose := skeleton.global_transform * skeleton.get_bone_global_pose(
				skeleton.find_bone(bone.bone_name)
			)
			var rest := skeleton.global_transform * skeleton.get_bone_global_rest(
				skeleton.find_bone(bone.bone_name)
			)
			assert_float(pose.basis.get_scale().x).is_equal_approx(rest.basis.get_scale().x, 0.01)
		# The paws hang off IK root bones, not the legs: they must come along.
		for pair in [["FF.L", "FrontLowerLeg.L"], ["FFB.R", "BackLowerLeg.R"]]:
			var paw := skeleton.find_bone(pair[0])
			var leg := skeleton.find_bone(pair[1])
			var reach := (
				skeleton.get_bone_global_rest(paw).origin.distance_to(
					skeleton.get_bone_global_rest(leg).origin
				)
			)
			var now := (
				skeleton.get_bone_global_pose(paw).origin.distance_to(
					skeleton.get_bone_global_pose(leg).origin
				)
			)
			assert_float(now).is_equal_approx(reach, reach * 0.35)
		assert_array(creature.find_children("RagdollCarry", "", true, false)).is_empty()
		_creature.free()
		_creature = null


func test_body_mode_uses_the_capsule_without_a_model() -> void:
	var creature := _spawn(CREATURE)
	creature.ragdoll.activate(Vector3.ZERO)
	var body := creature.ragdoll.get_bodies()[0] as RigidBody3D
	assert_object((body.get_child(0) as CollisionShape3D).shape).is_same(creature.collision.shape)


func test_ignores_the_living() -> void:
	var creature := _spawn(VOID)
	var other: Creature = auto_free(VOID.instantiate())
	add_child(other)
	other.global_position = Vector3(0, 0, -1)
	creature.ragdoll.activate(Vector3.ZERO)
	for body in creature.ragdoll.get_bodies():
		assert_array(body.get_collision_exceptions()).contains([other])


func test_reset_stands_it_up_again() -> void:
	var creature := _spawn(VOID)
	var model := creature.visual as PixelModel
	creature.ragdoll.activate(Vector3(0, 10, 60))
	await _frames(30)
	creature.ragdoll.reset()
	assert_bool(creature.ragdoll.is_active()).is_false()
	assert_bool(model.is_ragdolling()).is_false()
	assert_array(creature.find_children("*", "PhysicalBone3D", true, false)).is_empty()
	for tree in model.get_locomotion_trees():
		assert_bool(tree.active).is_true()
	await _frames(5)
	var skeleton := model.get_capture_skeleton()
	assert_float(skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin.y).is_greater(1.0)
