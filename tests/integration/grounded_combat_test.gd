extends GdUnitTestSuite
## The grounded combat checks, on real void bodies (the one scene the player
## and every NPC use), stepped by hand at 60 steps a second:
##   1. weapon socket integrity through strikes, hit-stops and root motion
##   2. grounded movement: feet stay planted, walls and ledges stop steps
##   3. hit-stop isolation: attacker and victim freeze, a bystander does not
##   4. player / AI parity on the shared skeleton, navigation yields to root
##      motion without snapping
##   5. input buffering and recovery windows

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const FISTS := preload("res://items/weapons/fists.tres")
const STEP := 1.0 / 60.0

var _bodies: Array[VoidCreature] = []


func before_test() -> void:
	_bodies.clear()


func after_test() -> void:
	Input.action_release(&"attack")


## A void at [param at] aiming along [param aim], driven by a bare
## EntityController (or [param brain]), stepped by hand.
func _body(at: Vector3, aim: Vector3, brain: EntityController = null) -> VoidCreature:
	var creature: VoidCreature = auto_free(VOID.instantiate())
	add_child(creature)
	creature.set_physics_process(false)
	creature.stamina.set_physics_process(false)
	creature.stun.set_physics_process(false)
	creature.movement.gravity = 0.0
	creature.global_position = at
	# Stepped by hand, the skeleton never updates its attachments: swings
	# land as area strikes (weapon_contact_test covers the tracked blade).
	creature.hitbox.track_weapon = false
	if brain == null:
		brain = EntityController.new()
	auto_free(brain)
	creature.add_child(brain)
	creature.controller = brain
	brain.aim_override = aim
	creature.facing.face_towards(aim)
	creature.visual.yaw = FacingComponent.yaw_of(aim)
	_bodies.append(creature)
	return creature


func _animator(creature: VoidCreature) -> CombatAnimator:
	return creature.get_node("CombatAnimator") as CombatAnimator


## One 60 Hz frame for every body: physics step, then the frame's animation.
func _step(count: int = 1) -> void:
	for i in count:
		for body in _bodies:
			if body.controller is NpcController:
				(body.controller as NpcController).tick(STEP)
			body._physics_process(STEP)
			body.stamina.tick(STEP)
			body.stun.tick(STEP)
		for body in _bodies:
			body.weapon_visual._process(STEP)
			_animator(body)._process(STEP)
			body.visual._process(STEP)


func _tap(body: VoidCreature) -> void:
	body.controller.attack_override = true
	_step()
	body.controller.attack_override = false


func _await_physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


## Ground position of [param bone] on the drawn-in-the-world copy.
func _bone_world(body: VoidCreature, bone: StringName) -> Vector3:
	var skeleton := body.visual.get_simulation_skeleton()
	var index := skeleton.find_bone(bone)
	return skeleton.global_transform * skeleton.get_bone_global_pose(index).origin


func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


## A clip with nothing but RootMotion: [param units] forward (+Z, the
## model's front) over [param seconds], in hips heights.
func _lunge_clip(units: float, seconds: float) -> Animation:
	var clip := Animation.new()
	clip.length = seconds
	var track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(track, RootMotionBaker.TRACK)
	clip.position_track_insert_key(track, 0.0, Vector3.ZERO)
	clip.position_track_insert_key(track, seconds, Vector3(0.0, 0.0, units))
	return clip


## Adds [param clip] to [param body]'s action library as test_lunge.
func _give_lunge(body: VoidCreature, clip: Animation) -> void:
	var library := (body.visual.actions as AnimationLibrary).duplicate() as AnimationLibrary
	library.add_animation(&"test_lunge", clip)
	body.visual.actions = library


func _static_box(size: Vector3, at: Vector3) -> StaticBody3D:
	var wall: StaticBody3D = auto_free(StaticBody3D.new())
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	add_child(wall)
	wall.global_position = at
	return wall


# --- 3. Hit-stop isolation ----------------------------------------------------


func test_hit_stop_freezes_attacker_and_victim_only() -> void:
	var attacker := _body(Vector3.ZERO, Vector3.FORWARD)
	var victim := _body(Vector3(0, 0, -0.7), Vector3.BACK)
	var bystander := _body(Vector3(3, 0, 0), Vector3.FORWARD)
	bystander.controller.move_override = Vector2(0, -1)
	await _await_physics()
	_step(30)  # the bystander is up to speed
	var speed := bystander.movement.get_max_speed()
	_tap(attacker)
	var frozen_steps := 0
	var saw_freeze := false
	for i in 60:
		var before := bystander.global_position
		var phase_before := attacker.attack.phase_time
		_step()
		if attacker.hit_stop.is_active():
			saw_freeze = true
			frozen_steps += 1
			# Both sides of the blow are frozen, at the same depth...
			assert_bool(victim.hit_stop.is_active()).is_true()
			assert_float(attacker.get_time_scale()).is_between(0.02, 0.05)
			assert_float(victim.get_time_scale()).is_equal(attacker.get_time_scale())
			assert_float(attacker.visual.local_time_scale).is_between(0.02, 0.05)
			# ...the attacker's swing all but stops...
			assert_float(attacker.attack.phase_time - phase_before).is_less(STEP * 0.06)
			# ...and the bystander walks on at full pace on its own clock.
			assert_float(bystander.get_time_scale()).is_equal(1.0)
			assert_float(bystander.visual.local_time_scale).is_equal(1.0)
			assert_float(_flat(bystander.global_position - before).length()).is_equal_approx(
				speed * STEP, 0.0005
			)
			# The game's clocks are untouched.
			assert_float(Engine.time_scale).is_equal(1.0)
			assert_bool(get_tree().paused).is_false()
	assert_bool(saw_freeze).is_true()
	assert_float(victim.health.current_health).is_less(victim.health.max_health)
	# 60-100 ms of freeze.
	assert_float(frozen_steps * STEP).is_between(0.06, 0.1)


func test_parry_freezes_both_duelists_not_the_game() -> void:
	var attacker := _body(Vector3.ZERO, Vector3.RIGHT)
	var defender := _body(Vector3(1, 0, 0), Vector3.LEFT)
	for body: VoidCreature in [attacker, defender]:
		body.weapon.known_skills = [&"swords"]
		body.weapon.equip(SWORD)
		body.weapon_visual.draw(false)
	await _await_physics()
	_step()
	_tap(attacker)
	_step(int(round((SWORD.light_strike_time - 0.05) / STEP)))
	defender.controller.block_override = true
	var parried := [false]
	defender.parry.parried.connect(func(_h: HitData, _p: bool) -> void: parried[0] = true)
	for i in 20:
		_step()
		if parried[0]:
			break
	assert_bool(parried[0]).is_true()
	assert_bool(attacker.hit_stop.is_active()).is_true()
	assert_bool(defender.hit_stop.is_active()).is_true()
	assert_float(Engine.time_scale).is_equal(1.0)


# --- 2. Grounded movement -----------------------------------------------------


## [param clip] as it was before RootMotionBaker: its travel back in the
## hips, no root track.
func _unbake(clip: Animation) -> Animation:
	var out := clip.duplicate(true) as Animation
	var root := RootMotionBaker.find_root_track(out)
	var hips := out.find_track(RootMotionBaker.HIPS_PATH, Animation.TYPE_POSITION_3D)
	for key in out.track_get_key_count(hips):
		var time := out.track_get_key_time(hips, key)
		var value: Vector3 = out.track_get_key_value(hips, key)
		out.track_set_key_value(hips, key, value + out.position_track_interpolate(root, time))
	out.remove_track(root)
	return out


func test_root_motion_feet_land_where_the_clip_puts_them() -> void:
	# The same heavy flinch two ways: baked, moving the body by root motion,
	# and as the clip was made (travel in the hips) played on the spot. The
	# second is the clip's own foot contacts; the first must match it, so
	# the body's travel follows the feet and nothing skates.
	var home := Vector3(20, 0, 20)
	var other := Vector3(25, 0, 20)
	var moved := _body(home, Vector3.FORWARD)
	var in_place := _body(other, Vector3.FORWARD)
	var baked := moved.visual.actions.get_animation(&"hit_heavy")
	var library := (in_place.visual.actions as AnimationLibrary).duplicate() as AnimationLibrary
	library.add_animation(&"hit_heavy_unbaked", _unbake(baked))
	in_place.visual.actions = library
	for body: VoidCreature in [moved, in_place]:
		body.hit_stop.enabled = false
	await _await_physics()
	_step(20)
	moved.visual.play_action(&"hit_heavy", 0.0, 1.0, false, 0.05, 0.2)
	in_place.visual.play_action(&"hit_heavy_unbaked", 0.0, 1.0, false, 0.05, 0.2)
	var compared := 0
	var farthest := 0.0
	var worst := 0.0
	for i in int(baked.length / STEP) - 15:
		_step()
		farthest = maxf(farthest, _flat(moved.global_position - home).length())
		if moved.visual.body_blend < 0.999:
			continue
		compared += 1
		for foot: StringName in [&"LeftFoot", &"RightFoot", &"Hips"]:
			var a := _bone_world(moved, foot) - home
			var b := _bone_world(in_place, foot) - other
			worst = maxf(worst, a.distance_to(b))
	assert_int(compared).is_greater(30)
	# The body really travels with the stagger (and comes back with it)...
	assert_float(farthest).is_greater(0.1)
	# ...and every foot is where the clip puts it, to the centimetre.
	assert_float(worst).is_less(0.01)


func test_root_motion_moves_the_body_where_it_faces() -> void:
	var body := _body(Vector3.ZERO, Vector3.RIGHT)
	_give_lunge(body, _lunge_clip(1.0, 0.5))
	_step(20)
	body.visual.play_action(&"test_lunge", 0.0, 1.0, false, 0.05, 0.1)
	_step(40)
	var moved := body.global_position
	var expected := body.visual.get_simulation_skeleton().motion_scale
	assert_float(moved.x).is_equal_approx(expected, 0.03)
	assert_float(absf(moved.z)).is_less(0.01)
	assert_bool(body.root_motion.is_driving()).is_false()


func test_root_motion_step_stops_at_a_wall() -> void:
	var body := _body(Vector3.ZERO, Vector3.FORWARD)
	_static_box(Vector3(4, 3, 0.4), Vector3(0, 1.5, -0.8))
	_give_lunge(body, _lunge_clip(2.0, 0.6))
	await _await_physics()
	_step(20)
	body.visual.play_action(&"test_lunge", 0.0, 1.0, false, 0.05, 0.1)
	_step(50)
	# Moved up to the wall (face at z = -0.6) and no further than the capsule
	# allows.
	assert_float(body.global_position.z).is_less(-0.2)
	assert_float(body.global_position.z).is_greater_equal(-0.6 + 0.25 - 0.02)


func test_root_motion_step_stops_at_a_ledge() -> void:
	var body := _body(Vector3.ZERO, Vector3.FORWARD)
	body.movement.gravity = 20.0
	# Floor top at y = 0, its edge at z = -0.6.
	_static_box(Vector3(4, 1, 6), Vector3(0, -0.5, 2.4))
	_give_lunge(body, _lunge_clip(3.0, 0.8))
	await _await_physics()
	_step(20)
	assert_bool(body.is_on_floor()).is_true()
	body.visual.play_action(&"test_lunge", 0.0, 1.0, false, 0.05, 0.1)
	var stopped := false
	for i in 60:
		_step()
		stopped = stopped or body.root_motion.stopped_at_ledge
	assert_bool(stopped).is_true()
	assert_float(body.global_position.z).is_greater(-0.6)
	assert_float(body.global_position.y).is_greater(-0.05)
	assert_bool(body.is_on_floor()).is_true()


func test_committed_strike_holds_the_body_still() -> void:
	var body := _body(Vector3.ZERO, Vector3.FORWARD)
	body.weapon.known_skills = [&"swords"]
	body.weapon.equip(SWORD)
	body.weapon_visual.draw(false)
	_step()
	_tap(body)
	body.controller.move_override = Vector2(1, 0)
	_step()  # let go: the light swing starts
	assert_bool(body.attack.is_committed()).is_true()
	var start := body.global_position
	while body.attack.is_committed():
		_step()
	# The sword's light strikes plant the feet (no root motion, body_weight 0):
	# walking input during the blow did not slide the body.
	assert_float(_flat(body.global_position - start).length()).is_less(0.03)
	_step(20)
	assert_float(body.global_position.x - start.x).is_greater(0.3)


# --- 1. Weapon socket integrity ---------------------------------------------


func test_weapon_stays_in_the_hand_through_strike_hit_stop_and_root_motion() -> void:
	var body := _body(Vector3.ZERO, Vector3.FORWARD)
	var victim := _body(Vector3(0, 0, -1.0), Vector3.BACK)
	body.weapon.known_skills = [&"swords"]
	body.weapon.equip(SWORD)
	body.weapon_visual.draw(false)
	await _await_physics()
	_step(10)
	# A heavy: charged, released into the victim (hit-stop) with root motion.
	body.controller.attack_override = true
	_step(30)
	body.controller.attack_override = false
	var froze := false
	var drove := false
	var skeleton := body.visual.get_simulation_skeleton()
	var hand := skeleton.find_bone(&"RightHand")
	var weapon: Node3D
	for node in body.weapon_visual.get_weapon_nodes():
		if node.get_parent() is BoneAttachment3D and node.is_inside_tree():
			if (node.get_parent() as BoneAttachment3D).get_skeleton() == skeleton:
				weapon = node
	assert_object(weapon).is_not_null()
	var offset := weapon.transform
	# The hand as the skin draws it: read when the skeleton has finished its
	# update (animation, then the fist, torso and body modifiers).
	var drawn_hand := [Transform3D()]
	skeleton.skeleton_updated.connect(
		func() -> void:
			drawn_hand[0] = skeleton.global_transform * skeleton.get_bone_global_pose(hand)
	)
	for i in 50:
		_step()
		froze = froze or body.hit_stop.is_active()
		drove = drove or body.root_motion.is_driving()
		# Let the frame apply the skeleton (modifiers, attachments).
		await get_tree().process_frame
		var bone: Transform3D = drawn_hand[0]
		var socket := (weapon.get_parent() as Node3D).global_transform
		assert_vector(socket.origin).is_equal_approx(bone.origin, Vector3.ONE * 0.002)
		for axis in 3:
			assert_float(socket.basis[axis].normalized().dot(bone.basis[axis].normalized())).is_greater(
				0.999
			)
		# The grip itself never shifts in the hand (sword attacks keep it).
		assert_bool(weapon.transform.is_equal_approx(offset)).is_true()
	assert_bool(froze).is_true()
	assert_bool(drove).is_true()
	assert_float(victim.health.current_health).is_less(victim.health.max_health)


# --- 4. Player / AI parity ------------------------------------------------


func test_player_input_and_ai_play_the_same_swing() -> void:
	# The player's body, driven by the real input action...
	var player := _body(Vector3.ZERO, Vector3.FORWARD, PlayerController.new())
	var player_dummy := _body(Vector3(0, 0, -0.7), Vector3.BACK)
	# ...and an NPC's, driven by its brain, aiming at its own dummy.
	var npc_brain := NpcController.new()
	var npc := _body(Vector3(6, 0, 0), Vector3.FORWARD, npc_brain)
	var npc_dummy := _body(Vector3(6, 0, -0.7), Vector3.BACK)
	npc_brain.body = npc
	npc_brain.health = npc.health
	npc_brain.stamina = npc.stamina
	npc_brain.movement = npc.movement
	npc_brain.facing = npc.facing
	npc_brain.weapon = npc.weapon
	npc_brain.weapon_visual = npc.weapon_visual
	npc_brain.attack = npc.attack
	npc_brain.parry = npc.parry
	npc_brain.off_hand = npc.off_hand
	npc_brain.stun = npc.stun
	npc_brain.root_motion = npc.root_motion
	npc_brain.aim_override = null
	# The dummies stand their ground: a knock-back would carry the NPC's out
	# of reach and its brain would walk after it, which the player doesn't.
	player_dummy.receiver.movement = null
	npc_dummy.receiver.movement = null
	npc_dummy.add_to_group(&"parity_target")
	npc_brain.target_group = &"parity_target"
	npc_brain.attack_pause = 10.0
	# Each body's swing from the step it started on: [clip, clip time, travel].
	var frames := {player: [], npc: []}
	var started_at := {player: -1, npc: -1}
	var origin := {player: player.global_position, npc: npc.global_position}
	for body: VoidCreature in [player, npc]:
		body.attack.attack_started.connect(
			func(_k: WeaponComponent.AttackKind) -> void:
				if started_at[body] < 0:
					started_at[body] = frames[body].size()
		)
	await _await_physics()
	for i in 90:
		# The player presses and lets go of the real attack button.
		if i == 5:
			Input.action_press(&"attack")
		elif i == 6:
			Input.action_release(&"attack")
		_step()
		for body: VoidCreature in [player, npc]:
			frames[body].append(
				[
					body.visual.get_action_clip(),
					body.visual.get_action_time(),
					body.global_position - origin[body],
				]
			)
	assert_int(started_at[player]).is_greater_equal(0)
	assert_int(started_at[npc]).is_greater_equal(0)
	var swing := {}
	for body: VoidCreature in [player, npc]:
		swing[body] = frames[body].slice(started_at[body], started_at[body] + 40)
		assert_int(swing[body].size()).is_equal(40)
	for i in 40:
		var a: Array = swing[player][i]
		var b: Array = swing[npc][i]
		assert_str(String(b[0])).is_equal(String(a[0]))
		assert_float(b[1]).is_equal_approx(a[1], 0.001)
		assert_vector(b[2] - swing[npc][0][2]).is_equal_approx(
			a[2] - swing[player][0][2], Vector3.ONE * 0.001
		)
	assert_float(npc_dummy.health.current_health).is_equal(player_dummy.health.current_health)


func test_npc_hands_the_body_to_root_motion_and_takes_it_back_smoothly() -> void:
	var brain := NpcController.new()
	var npc := _body(Vector3.ZERO, Vector3.FORWARD, brain)
	brain.body = npc
	brain.health = npc.health
	brain.stamina = npc.stamina
	brain.movement = npc.movement
	brain.facing = npc.facing
	brain.weapon = npc.weapon
	brain.weapon_visual = npc.weapon_visual
	brain.attack = npc.attack
	brain.parry = npc.parry
	brain.off_hand = npc.off_hand
	brain.stun = npc.stun
	brain.root_motion = npc.root_motion
	brain.aim_override = null
	# Bare-handed jabs keep the feet planted: punch with hooks that step in
	# (fist_hook carries root motion).
	var hooks := (npc.weapon.unarmed as WeaponData).duplicate() as WeaponData
	var hook := AttackAnimation.new()
	hook.clip = &"fist_hook"
	hook.start_time = 0.1
	hook.strike_start_time = 0.32
	hook.contact_time = 0.4
	hook.end_time = 0.7
	hook.body_weight = 0.5
	hooks.light_attacks = [hook]
	npc.weapon.unarmed = hooks
	var target := _body(Vector3(0, 0, -0.75), Vector3.BACK)
	target.add_to_group(&"yield_target")
	brain.target_group = &"yield_target"
	brain.attack_pause = 10.0
	await _await_physics()
	var driven_moves: Array[Vector2] = []
	var was_driving := false
	var handed_back := false
	var hand_back_step := -1
	var last := npc.global_position
	var last_velocity := Vector3.ZERO
	var biggest_jump := 0.0
	for i in 150:
		_step()
		if handed_back and i == hand_back_step:
			# Let the physics server see the target's new place.
			await get_tree().physics_frame
		if npc.root_motion.is_driving():
			was_driving = true
			driven_moves.append(brain.get_move_input())
		elif was_driving and not handed_back:
			handed_back = true
			hand_back_step = i + 1
			# The fight moves on: the target steps back, the NPC gives chase
			# from where the step left it.
			target.global_position = Vector3(0, 0, -4)
		var velocity := (npc.global_position - last) / STEP
		if handed_back:
			biggest_jump = maxf(biggest_jump, _flat(velocity - last_velocity).length())
		last_velocity = velocity
		last = npc.global_position
	assert_bool(was_driving).is_true()
	assert_bool(handed_back).is_true()
	for move in driven_moves:
		assert_vector(move).is_equal(Vector2.ZERO)
	# It chased the target down afterwards...
	assert_int(brain.state).is_in([NpcController.State.CHASE, NpcController.State.ATTACK])
	assert_float(npc.global_position.z).is_less(-2.5)
	# ...and from the hand-back on no step changes the body's speed by more
	# than walking's own acceleration allows (a snap would be several m/s).
	var accel_step := npc.movement.walk_speed / npc.movement.acceleration_time * STEP
	assert_float(biggest_jump).is_less(accel_step + 0.6)


# --- 5. Input buffering and recovery windows ----------------------------------


func test_press_mid_strike_never_cuts_the_blow_and_chains_late() -> void:
	var body := _body(Vector3.ZERO, Vector3.FORWARD)
	body.weapon.known_skills = [&"swords"]
	body.weapon.equip(SWORD)
	body.weapon_visual.draw(false)
	_step()
	var started: Array[StringName] = []
	_animator(body).animation_changed.connect(
		func(anim: AttackAnimation) -> void:
			if anim != null:
				started.append(anim.clip)
	)
	_tap(body)
	# Press again during the active frames.
	var before_press := int(SWORD.light_strike_time / STEP) - 2
	_step(before_press)
	_tap(body)
	var lowest_blend := 1.0
	var blended_in := false
	var clip_times: Array[float] = []
	while started.size() < 2:
		_step()
		# Until the window opens the first blow plays on untouched.
		if started.size() == 1:
			clip_times.append(body.visual.get_action_time())
			assert_bool(
				body.attack.phase != MeleeAttackComponent.Phase.RECOVERY
				or not body.attack.is_in_cancel_window()
				or body.attack.has_buffered_press()
			).is_true()
		if body.visual.get_action_blend() >= 0.99:
			blended_in = true
		if blended_in:
			lowest_blend = minf(lowest_blend, body.visual.get_action_blend())
		if clip_times.size() > 120:
			break
	assert_int(started.size()).is_equal(2)
	assert_str(String(started[1])).is_equal("sword_swing_b")
	for i in range(1, clip_times.size()):
		assert_float(clip_times[i]).is_greater_equal(clip_times[i - 1])
	# The chain came in the late recovery, not before.
	var recovery_steps := SWORD.light_recovery * SWORD.cancel_window / STEP
	assert_float(float(before_press + 1 + clip_times.size())).is_greater_equal(
		SWORD.light_strike_time / STEP + recovery_steps - 2
	)
	# The next swing blends over the last one: the arms never drop back to idle.
	assert_float(lowest_blend).is_greater(0.9)
