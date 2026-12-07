extends GdUnitTestSuite
## The VoidCreature entity on its own, as an NPC would use it, and as the player.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const PLAYER := preload("res://entities/characters/player/player.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")

var _ground: StaticBody3D


class GrassSpy:
	extends Node
	var stamps: Array = []

	func stamp_trample_sector(origin: Vector3, aim: Vector3, radius: float, arc: float) -> void:
		stamps.append([origin, aim, radius, arc])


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
	_ground.free()


## [param scene] is a PackedScene or a CharacterData (both instantiate).
func _spawn(scene: Resource, data: VoidData = null) -> VoidCreature:
	var creature := scene.call(&"instantiate") as VoidCreature
	if data != null:
		creature.data = data
	add_child(creature)
	return creature


func _step(creature: VoidCreature, frames: int) -> void:
	for i in frames:
		creature._physics_process(1.0 / 60.0)
		creature.visual._process(1.0 / 60.0)


func _brain(creature: VoidCreature) -> EntityController:
	var brain := EntityController.new()
	creature.add_child(brain)
	creature.controller = brain
	return brain


func test_draws_the_rigged_model_as_pixels() -> void:
	var creature := _spawn(VOID)
	var model := creature.visual.get_model()
	assert_object(model).is_not_null()
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	assert_int(skeletons.size()).is_equal(1)
	var skeleton := skeletons[0] as Skeleton3D
	# The Mixamo rig is imported through the shared humanoid bone map, so it
	# becomes Godot's standard humanoid skeleton. Any humanoid imported the
	# same way can play the same clips.
	assert_str(skeleton.name).is_equal("GeneralSkeleton")
	assert_bool(skeleton.is_unique_name_in_owner()).is_true()
	for bone in [
		"Hips",
		"Spine",
		"Chest",
		"UpperChest",
		"Head",
		"LeftUpperArm",
		"RightHand",
		"LeftUpperLeg",
		"RightFoot"
	]:
		assert_int(skeleton.find_bone(bone)).is_greater_equal(0)
	# One skinned Body mesh: skin and eyes are its two material slots.
	var meshes := model.find_children("*", "MeshInstance3D", true, false)
	assert_int(meshes.size()).is_equal(1)
	assert_str(meshes[0].name).is_equal("Body")
	for mesh in meshes:
		assert_object((mesh as MeshInstance3D).skin).is_not_null()
	creature.free()


func test_model_is_one_and_a_half_metres_tall() -> void:
	var creature := _spawn(VOID)
	var top := 0.0
	for mesh in creature.visual.get_model().find_children("*", "MeshInstance3D", true, false):
		var aabb := (mesh as MeshInstance3D).get_aabb()
		top = maxf(top, aabb.end.y)
	assert_float(top).is_equal_approx(1.5, 0.02)
	creature.free()


func test_capture_is_128_px_square_by_default() -> void:
	var creature := _spawn(VOID)
	assert_vector(Vector2(creature.visual.get_capture_viewport().size)).is_equal(Vector2(128, 128))
	creature.free()


func test_capture_resolution_comes_from_data() -> void:
	var data := VoidData.new()
	data.capture_pixels = 64
	var creature := _spawn(VOID, data)
	assert_vector(Vector2(creature.visual.get_capture_viewport().size)).is_equal(Vector2(64, 64))
	assert_float(creature.visual.pixel_size).is_equal_approx(2.4 / 64.0, 0.0001)
	creature.free()


func test_without_controller_stands_still() -> void:
	var creature := _spawn(VOID)
	_step(creature, 30)
	assert_vector(creature.global_position).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.01)
	assert_str(String(creature.visual.state)).is_equal("idle")
	creature.free()


func test_any_controller_drives_it_and_it_faces_its_walk() -> void:
	var creature := _spawn(VOID)
	var brain := _brain(creature)
	brain.move_override = Vector2.RIGHT
	_step(creature, 30)
	assert_float(creature.velocity.x).is_equal_approx(creature.movement.walk_speed, 0.01)
	assert_float(creature.global_position.x).is_greater(0.0)
	assert_vector(creature.visual.get_forward()).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.01)
	creature.free()


func test_model_turns_freely_to_the_aim() -> void:
	var creature := _spawn(VOID)
	var brain := _brain(creature)
	var aim := Vector3(1, 0, -2).normalized()
	brain.aim_override = aim
	_step(creature, 30)
	assert_vector(creature.visual.get_forward()).is_equal_approx(aim, Vector3.ONE * 0.01)
	# The 4-way facing (used by attacks) still snaps.
	assert_int(creature.facing.facing).is_equal(FacingComponent.Direction.NORTH)
	creature.free()


func test_turning_is_smooth_not_instant() -> void:
	var creature := _spawn(VOID)
	var brain := _brain(creature)
	creature.visual.yaw = FacingComponent.yaw_of(Vector3.BACK)
	brain.aim_override = Vector3.FORWARD
	_step(creature, 1)
	var forward := creature.visual.get_forward()
	assert_float(forward.dot(Vector3.FORWARD)).is_less(0.0)
	_step(creature, 20)
	assert_vector(creature.visual.get_forward()).is_equal_approx(Vector3.FORWARD, Vector3.ONE * 0.01)
	creature.free()


func test_locked_facing_holds_the_model() -> void:
	var creature := _spawn(VOID)
	var brain := _brain(creature)
	creature.facing.locked = true
	brain.aim_override = Vector3.RIGHT
	_step(creature, 30)
	assert_vector(creature.visual.get_forward()).is_equal_approx(Vector3.BACK, Vector3.ONE * 0.01)
	creature.free()


func test_data_is_applied_to_components() -> void:
	var data := VoidData.new()
	data.walk_speed = 2.0
	data.acceleration_time = 0.2
	data.max_health = 60.0
	data.max_stamina = 80.0
	data.stamina_regen_per_second = 5.0
	var creature := _spawn(VOID, data)
	assert_float(creature.movement.walk_speed).is_equal(2.0)
	assert_float(creature.movement.acceleration_time).is_equal(0.2)
	assert_float(creature.health.current_health).is_equal(60.0)
	assert_float(creature.stamina.current_stamina).is_equal(80.0)
	assert_float(creature.stamina.regen_per_second).is_equal(5.0)
	creature.free()


func test_generic_void_hides_facing_ring() -> void:
	var creature := _spawn(VOID)
	assert_bool(creature.facing_indicator.visible).is_false()
	creature.free()


func test_player_is_a_void_with_player_controller() -> void:
	var player := _spawn(PLAYER)
	assert_object(player).is_instanceof(VoidCreature)
	assert_object(player.controller).is_instanceof(PlayerController)
	assert_bool(player.facing_indicator.visible).is_false()
	assert_bool(player.is_in_group(&"player")).is_true()
	player.free()


func test_dead_void_does_not_move_and_falls_over() -> void:
	var creature := _spawn(VOID)
	var brain := _brain(creature)
	brain.move_override = Vector2.RIGHT
	creature.health.take_damage(1000.0)
	_step(creature, 30)
	assert_float(creature.velocity.x).is_equal(0.0)
	assert_float(creature.global_position.x).is_equal_approx(0.0, 0.01)
	assert_str(String(creature.visual.state)).is_equal("death")
	assert_float(creature.visual.get_death_progress()).is_equal(1.0)
	creature.revive()
	assert_str(String(creature.visual.state)).is_equal("idle")
	creature.visual._process(1.0 / 60.0)
	assert_float(creature.visual.get_death_progress()).is_equal(0.0)
	assert_float(creature.health.current_health).is_equal(creature.health.max_health)
	creature.free()


func test_hit_bleeds_dark_purple_on_the_body() -> void:
	var creature := _spawn(VOID)
	var effects := creature.get_node(^"HitEffectsComponent") as HitEffectsComponent
	var hit := HitData.new()
	hit.amount = 5.0
	creature.hurtbox.receive_hit(hit)
	var stains := effects.get_body_stains()
	assert_int(stains.size()).is_equal(1)
	assert_object(stains[0].modulate).is_equal(VoidData.VOID_BLOOD)
	# The old red flash is gone from the materials.
	var material := creature.visual.get_toon_materials()[0]
	assert_that(material.get_shader_parameter(&"flash_color")).is_null()
	creature.free()


func test_unarmed_attack_keeps_idle_state() -> void:
	var creature := _spawn(VOID)
	var brain := _brain(creature)
	brain.attack_override = true
	_step(creature, 1)
	brain.attack_override = false
	_step(creature, 2)
	assert_bool(creature.attack.is_attacking()).is_true()
	assert_str(String(creature.visual.state)).is_equal("idle")
	creature.free()


func test_sword_hits_void_in_front() -> void:
	var attacker := _spawn(VOID)
	attacker.weapon.equip(SWORD)
	attacker.weapon_visual.draw(false)
	attacker.weapon.known_skills = [&"swords"]
	# Stepped by hand, the skeleton never moves the blade: an area strike
	# (weapon_contact_test covers the tracked blade).
	attacker.hitbox.track_weapon = false
	var target := _spawn(VOID)
	target.global_position = Vector3(0, 0, -1)
	target.health.injury_ratio = 0.0
	var brain := _brain(attacker)
	brain.aim_override = Vector3.FORWARD
	await get_tree().physics_frame
	brain.attack_override = true
	_step(attacker, 1)
	brain.attack_override = false
	_step(attacker, 20)
	assert_float(target.health.current_health).is_less(target.health.max_health)
	assert_float(attacker.health.current_health).is_equal(attacker.health.max_health)
	attacker.free()
	target.free()


func test_sword_swing_flattens_grass_without_a_ground_swoosh() -> void:
	var grass := GrassSpy.new()
	grass.add_to_group(&"grass_field")
	add_child(grass)
	var creature := _spawn(VOID)
	creature.weapon.equip(SWORD)
	creature.weapon_visual.draw(false)
	var brain := _brain(creature)
	brain.aim_override = Vector3.LEFT
	brain.attack_override = true
	_step(creature, 1)
	brain.attack_override = false
	_step(creature, 20)
	assert_int(grass.stamps.size()).is_equal(1)
	assert_vector(grass.stamps[0][1]).is_equal_approx(Vector3.LEFT, Vector3.ONE * 0.001)
	assert_float(grass.stamps[0][2]).is_equal(SWORD.hit_radius)
	assert_int(creature.find_children("*", "SlashEffectComponent", true, false).size()).is_equal(0)
	creature.free()
	grass.free()


func test_void_skin_and_pixel_mode_come_from_data() -> void:
	var data := VoidData.new()
	data.pixel_mode = PixelModel.PixelMode.FULL
	data.eye_bloom = 3.0
	data.void_rim_color = Color.CYAN
	data.void_rim_strength = 1.5
	data.void_rim_width = 0.2
	var creature := _spawn(VOID, data)
	var model := creature.visual
	assert_str(model.void_surface).is_equal("void_skin")
	assert_int(model.pixel_mode).is_equal(PixelModel.PixelMode.FULL)
	assert_float(model.bloom_boost).is_equal(3.0)
	assert_that(model.void_rim_color).is_equal(Color.CYAN)
	assert_float(model.void_rim_strength).is_equal(1.5)
	assert_float(model.void_rim_width).is_equal(0.2)
	assert_int(model.get_void_materials().size()).is_equal(1)
	creature.free()


func test_void_without_pixel_art_is_drawn_in_the_scene() -> void:
	var data := VoidData.new()
	data.pixel_mode = PixelModel.PixelMode.OFF
	var creature := _spawn(VOID, data)
	assert_bool(creature.visual.get_display().visible).is_false()
	assert_int(creature.visual.pixel_mode).is_equal(PixelModel.PixelMode.OFF)
	var skin := creature.visual.get_void_materials()[0]
	assert_float(skin.get_shader_parameter(&"rim_cap")).is_equal(PixelModel.SCENE_RIM_CAP)
	creature.free()


func test_eye_glow_comes_from_data() -> void:
	var data := VoidData.new()
	data.eye_glow = 4.0
	data.eye_halo = 0.3
	var creature := _spawn(VOID, data)
	assert_float(creature.visual.emission_strength).is_equal(4.0)
	assert_float(creature.visual.glow_halo).is_equal(0.3)
	var glowing := 0
	for material in creature.visual.get_toon_materials():
		var emission: Color = material.get_shader_parameter(&"emission")
		if emission.get_luminance() > 0.1:
			glowing += 1
			assert_float(emission.get_luminance()).is_greater(1.0)
	assert_int(glowing).is_equal(1)
	creature.free()


func test_soft_glow_sits_on_both_eyes_and_follows_the_head() -> void:
	var creature := _spawn(VOID)
	assert_int(creature.visual.get_glows().size()).is_equal(2)
	var glows := creature.visual.get_glow_anchors()
	assert_int(glows.size()).is_equal(2)
	for glow in glows:
		var attachment := glow.get_parent() as BoneAttachment3D
		assert_object(attachment).is_not_null()
		assert_str(attachment.bone_name).is_equal("Head")
		# Eyes sit in the upper head, about 1.4 m up on the 1.5 m model.
		assert_float(glow.global_position.y).is_between(1.3, 1.5)
	# One eye each side of the face.
	assert_float(signf(glows[0].position.x)).is_not_equal(signf(glows[1].position.x))
	creature.free()


func test_soft_glow_rides_on_the_eye_and_the_head_hides_the_eyes() -> void:
	var creature := _spawn(VOID)
	# Children of the anchors, so they move with the head in the same frame
	# (placed from _process they trailed the animation by a frame).
	for i in creature.visual.get_glows().size():
		var glow := creature.visual.get_glows()[i]
		assert_object(glow.get_parent()).is_same(creature.visual.get_glow_anchors()[i])
		assert_bool(glow.top_level).is_false()
	# The eyes are not pulled towards the camera, so the head hides them.
	assert_float(creature.visual.emission_depth_bias).is_equal(0.0)
	creature.free()


func test_soft_glow_fades_when_facing_away_and_on_death() -> void:
	var creature := _spawn(VOID)
	var camera := Camera3D.new()
	add_child(camera)
	camera.global_transform = Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(35.0)), Vector3(0, 6, 8))
	creature.visual.camera_override = camera
	creature.visual.turn_speed = 0.0
	var brain := _brain(creature)
	brain.aim_override = Vector3.BACK
	_step(creature, 2)
	assert_float(creature.visual.get_glow_intensity()).is_equal_approx(creature.visual.soft_glow, 0.001)
	brain.aim_override = Vector3.FORWARD
	_step(creature, 2)
	assert_float(creature.visual.get_glow_intensity()).is_equal(0.0)
	brain.aim_override = Vector3.BACK
	_step(creature, 2)
	creature.health.take_damage(10000.0)
	creature.visual._process(1.0)
	assert_float(creature.visual.get_glow_intensity()).is_equal(0.0)
	camera.free()
	creature.free()


func test_soft_glow_can_be_turned_off() -> void:
	var data := VoidData.new()
	data.eye_soft_glow = 0.0
	var creature := _spawn(VOID, data)
	assert_int(creature.visual.get_glows().size()).is_equal(0)
	creature.free()


# --- Idle and jog animations --------------------------------------------------


func _settle(creature: VoidCreature, brain: EntityController, move: Vector2) -> void:
	brain.move_override = move
	_step(creature, 60)


func test_plays_idle_and_jog_clips_on_both_model_copies() -> void:
	var creature := _spawn(VOID)
	assert_bool(creature.visual.has_state(&"idle")).is_true()
	assert_bool(creature.visual.has_state(&"walk")).is_true()
	var trees := creature.visual.get_locomotion_trees()
	# One for the drawn copy, one for the shadow copy.
	assert_int(trees.size()).is_equal(2)
	for tree in trees:
		assert_bool(tree.active).is_true()
		for clip in [&"idle", &"jog_forward", &"jog_backward", &"jog_left", &"jog_right"]:
			assert_bool(tree.has_animation(clip)).is_true()
			assert_int(tree.get_animation(clip).loop_mode).is_equal(Animation.LOOP_LINEAR)
	creature.free()


func test_jog_blend_follows_movement_relative_to_facing() -> void:
	var creature := _spawn(VOID)
	creature.visual.turn_speed = 0.0
	var brain := _brain(creature)
	brain.aim_override = Vector3.FORWARD
	_settle(creature, brain, Vector2.ZERO)
	assert_vector(creature.visual.locomotion_blend).is_equal_approx(
		Vector2.ZERO, Vector2(0.01, 0.01)
	)
	var forward := creature.visual.get_forward()
	var right := forward.cross(Vector3.UP)
	# Each move direction lands on its clip: forward, backward, strafes.
	for move in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_settle(creature, brain, move)
		var v := creature.velocity.normalized()
		var expected := Vector2(v.dot(right), v.dot(forward)).round()
		assert_float(expected.length()).is_equal_approx(1.0, 0.001)
		assert_vector(creature.visual.locomotion_blend).is_equal_approx(
			expected, Vector2(0.05, 0.05)
		)
	# Stopping eases back to idle.
	_settle(creature, brain, Vector2.ZERO)
	assert_vector(creature.visual.locomotion_blend).is_equal_approx(
		Vector2.ZERO, Vector2(0.05, 0.05)
	)
	creature.free()


func test_jog_speeds_up_with_walk_speed_and_stops_on_death() -> void:
	var creature := _spawn(VOID)
	var brain := _brain(creature)
	_settle(creature, brain, Vector2.UP)
	var expected := creature.movement.walk_speed / (creature.data as VoidData).jog_animation_speed
	assert_float(creature.visual.get_locomotion_time_scale()).is_equal_approx(
		clampf(expected, 0.5, 2.0), 0.01
	)
	creature.health.take_damage(10000.0)
	_step(creature, 60)
	assert_vector(creature.visual.get_locomotion_target()).is_equal(Vector2.ZERO)
	assert_float(creature.visual.get_locomotion_time_scale()).is_equal(1.0)
	creature.free()


func test_jogging_moves_the_legs() -> void:
	var creature := _spawn(VOID)
	creature.visual.turn_speed = 0.0
	var brain := _brain(creature)
	brain.aim_override = Vector3.FORWARD
	_settle(creature, brain, Vector2.UP)
	var skeleton := (
		creature.visual.get_model().find_child("GeneralSkeleton", true, false) as Skeleton3D
	)
	var foot := skeleton.find_bone("LeftFoot")
	var tree := creature.visual.get_locomotion_trees()[0]
	var heights: Array[float] = []
	for i in 12:
		tree.advance(0.05)
		heights.append(skeleton.get_bone_global_pose(foot).origin.y)
	# The foot lifts and plants during the stride.
	assert_float(heights.max() - heights.min()).is_greater(0.08)
	creature.free()


func test_turning_on_the_spot_shuffles_the_feet() -> void:
	var creature := _spawn(VOID)
	creature.visual.turn_speed = 6.0
	var brain := _brain(creature)
	brain.aim_override = Vector3.FORWARD
	_step(creature, 60)
	assert_float(creature.visual.get_shuffle()).is_equal(0.0)
	# Sweep the aim round to the left (counter-clockwise from above).
	var angle := 0.0
	for i in 20:
		angle += 0.08
		brain.aim_override = Vector3.FORWARD.rotated(Vector3.UP, angle)
		_step(creature, 1)
	assert_float(creature.visual.get_shuffle()).is_greater(0.1)
	# Left turn: the blend leans to the left-stepping jog.
	assert_float(creature.visual.get_locomotion_target().x).is_less(0.0)
	_step(creature, 60)
	assert_float(creature.visual.get_shuffle()).is_equal(0.0)
	creature.free()


func test_open_hands_rest_curled_and_close_more_when_jogging() -> void:
	var creature := _spawn(VOID)
	var brain := _brain(creature)
	_settle(creature, brain, Vector2.ZERO)
	var fists := creature.visual.find_children("*", "FistModifier", true, false)
	assert_int(fists.size()).is_greater(0)
	for fist: FistModifier in fists:
		assert_float(fist.relaxed).is_equal_approx(creature.visual.hand_relaxed, 0.01)
		assert_float(fist.relaxed).is_greater(0.0)
	_settle(creature, brain, Vector2.UP)
	for fist: FistModifier in fists:
		assert_float(fist.relaxed).is_greater(creature.visual.hand_relaxed)
	creature.free()


func test_contact_shadow_sits_on_the_ground_under_the_feet() -> void:
	var creature := _spawn(VOID)
	_step(creature, 5)
	var contact := creature.get_node("ContactShadow") as ContactShadow
	contact._process(0.0)
	var patches := contact.get_patches()
	assert_int(patches.size()).is_equal(3)
	for patch in patches:
		assert_bool(patch.visible).is_true()
		assert_float(patch.global_position.y).is_equal_approx(creature.global_position.y + contact.lift, 0.001)
		# Under the body (a wide guard puts a foot forward), not off to one side.
		var offset := patch.global_position - creature.global_position
		assert_float(Vector2(offset.x, offset.z).length()).is_less(0.5)
	creature.free()


# --- Fists --------------------------------------------------------------------


func test_weapon_key_raises_and_holsters_bare_fists() -> void:
	var creature := _spawn(VOID)
	var brain := _brain(creature)
	_step(creature, 5)
	assert_bool(creature.fists_up).is_false()
	assert_float(creature.visual.combat_stance).is_equal(0.0)
	brain.toggle_weapon_override = true
	_step(creature, 1)
	brain.toggle_weapon_override = false
	# Raised: the guard comes up, fists clenched, and it stays (no decay).
	assert_bool(creature.fists_up).is_true()
	creature.visual.combat_stance_time = 0.5
	_step(creature, 120)
	assert_float(creature.visual.combat_stance).is_equal(1.0)
	# Holstered: the stance ends at once, however long was left.
	brain.toggle_weapon_override = true
	_step(creature, 1)
	brain.toggle_weapon_override = false
	assert_bool(creature.fists_up).is_false()
	_step(creature, 60)
	assert_float(creature.visual.combat_stance).is_equal(0.0)
	creature.free()


func test_wielding_a_weapon_drops_the_raised_fists() -> void:
	var creature := _spawn(VOID)
	_brain(creature)
	creature.fists_up = true
	creature.weapon.equip(SWORD)
	_step(creature, 2)
	assert_bool(creature.fists_up).is_false()
	creature.free()


# --- Death ----------------------------------------------------------------------


func test_death_ragdolls_for_good() -> void:
	var creature := _spawn(VOID)
	creature.weapon.equip(SWORD)
	creature.weapon_visual.draw(false)
	creature.health.take_damage(10000.0)
	assert_bool(creature.ragdoll.is_active()).is_true()
	assert_int(creature.ragdoll.mode).is_equal(RagdollComponent.Mode.BONES)
	await get_tree().process_frame
	assert_bool(creature.collision.disabled).is_true()
	assert_bool(creature.hurtbox_shape.disabled).is_true()
	for tree in creature.visual.get_locomotion_trees():
		assert_bool(tree.active).is_false()
	var hit := HitData.new()
	hit.amount = 5.0
	assert_float(creature.hurtbox.receive_hit(hit)).is_equal(0.0)
	# The sword stays in the hand.
	assert_bool(creature.weapon_visual.drawn).is_true()
	for weapon in creature.weapon_visual.get_weapon_nodes():
		assert_str((weapon.get_parent() as BoneAttachment3D).bone_name).is_equal(
			String(SWORD.hand_bone)
		)
	creature.free()


func test_revive_tears_the_ragdoll_down() -> void:
	var creature := _spawn(VOID)
	creature.health.take_damage(10000.0)
	await get_tree().process_frame
	creature.revive()
	await get_tree().process_frame
	assert_bool(creature.ragdoll.is_active()).is_false()
	assert_bool(creature.ragdoll.is_settled()).is_false()
	assert_bool(creature.collision.disabled).is_false()
	assert_bool(creature.hurtbox_shape.disabled).is_false()
	for tree in creature.visual.get_locomotion_trees():
		assert_bool(tree.active).is_true()
	creature.free()


func test_void_models_stand_with_straight_legs() -> void:
	# The rest pose's legs are what every retargeted clip moves, so an
	# A-stance there shows as a wide, stiff-legged gait (Fix Silhouette).
	for path in [
		"res://assets/characters/void_creature/void_male.glb",
		"res://assets/characters/void_creature/void_female.glb",
	]:
		var model := (load(path) as PackedScene).instantiate()
		var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for side in ["Left", "Right"]:
			var hip := skeleton.get_bone_global_rest(skeleton.find_bone(side + "UpperLeg")).origin
			var knee := skeleton.get_bone_global_rest(skeleton.find_bone(side + "LowerLeg")).origin
			var ankle := skeleton.get_bone_global_rest(skeleton.find_bone(side + "Foot")).origin
			for joint: Vector3 in [knee, ankle]:
				assert_float(Vector2(joint.x - hip.x, joint.z - hip.z).length()).is_less(0.01)
		model.free()


func test_void_models_curl_the_fingers_from_the_knuckles() -> void:
	# FistModifier bends HandMiddle1: it must sit at the knuckles, about half
	# way along the hand, or a fist folds the palm instead.
	for path in [
		"res://assets/characters/void_creature/void_male.glb",
		"res://assets/characters/void_creature/void_female.glb",
	]:
		var model := (load(path) as PackedScene).instantiate()
		var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		for side in ["Left", "Right"]:
			var wrist := skeleton.get_bone_global_rest(skeleton.find_bone(side + "Hand")).origin
			var knuckle := skeleton.get_bone_global_rest(
				skeleton.find_bone("mixamorig_%sHandMiddle1" % side)
			).origin
			assert_float(wrist.distance_to(knuckle)).is_greater(0.07)
		model.free()


func test_drawn_sword_and_shield_are_gripped_by_both_hands() -> void:
	var creature := _spawn(VOID)
	creature.weapon.equip(SWORD)
	creature.off_hand.equip(load("res://items/shields/wooden_shield.tres") as ShieldData)
	creature.weapon_visual.draw(false)
	_step(creature, 30)
	for side: StringName in [&"Left", &"Right"]:
		assert_float(creature.visual.get_fist(side)).is_equal_approx(1.0, 0.001)
	for fist: FistModifier in creature.visual.find_children("*", "FistModifier", true, false):
		assert_bool(fist.gripping[&"Left"]).is_true()
		assert_bool(fist.gripping[&"Right"]).is_true()
		# The thumbs have their own bones to wrap with.
		assert_int(fist.get_skeleton().find_bone("mixamorig_RightHandThumb1")).is_greater_equal(0)
	creature.weapon_visual.sheathe(false)
	_step(creature, 30)
	for side: StringName in [&"Left", &"Right"]:
		assert_float(creature.visual.get_fist(side)).is_equal_approx(0.0, 0.001)
	creature.free()
