extends GdUnitTestSuite
## NpcController: the pure decisions, then a real NPC stepped by hand next to
## a stand-in target (no ground, no navigation, no engine physics).

const NPC := preload("res://entities/characters/character.tscn")
const PLAYER := preload("res://entities/characters/player/player.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const IDLE := NpcController.State.IDLE
const ALERT := NpcController.State.ALERT
const CHASE := NpcController.State.CHASE
const ATTACK := NpcController.State.ATTACK
const RETURN := NpcController.State.RETURN
const STEP := 1.0 / 60.0
const REACH := 1.4

var _npc: Character
var _brain: NpcController
var _target: Node3D
var _kinds: Array = []


func before_test() -> void:
	_kinds.clear()
	_npc = auto_free(NPC.instantiate())
	add_child(_npc)
	_npc.set_physics_process(false)
	_npc.movement.gravity = 0.0
	_brain = _npc.controller
	_brain.set_physics_process(false)
	_brain.agent.avoidance_enabled = false
	_brain._uses_avoidance = false
	_npc.stamina.set_physics_process(false)
	_npc.equipment.equip(SWORD)
	_npc.attack.attack_started.connect(func(kind: int) -> void: _kinds.append(kind))
	_target = auto_free(Node3D.new())
	add_child(_target)
	_target.add_to_group(&"player")
	_target.global_position = Vector3(50, 0, 0)
	_brain.tick(STEP)


func _step(count: int = 1) -> void:
	for i in count:
		_npc.global_position.y = 0.0
		_npc._physics_process(STEP)
		_npc.weapon_visual._process(STEP)
		_npc.stamina.tick(STEP)
		_brain.tick(STEP)


## In ATTACK range, weapon drawn.
func _engage() -> void:
	_npc.weapon_visual.draw(false)
	_target.global_position = _npc.global_position + Vector3(0.9, 0, 0)
	_brain.state = CHASE


func test_notices_at_eight_metres() -> void:
	assert_int(_brain.next_state(IDLE, 8.01, REACH, false, false, true)).is_equal(IDLE)
	assert_int(_brain.next_state(IDLE, 8.0, REACH, false, false, true)).is_equal(ALERT)
	assert_int(_brain.next_state(IDLE, INF, REACH, false, false, true)).is_equal(IDLE)
	assert_int(_brain.next_state(RETURN, 8.0, REACH, false, false, false)).is_equal(ALERT)


func test_gives_up_past_fifteen_metres() -> void:
	for state in [ALERT, CHASE, ATTACK]:
		assert_int(_brain.next_state(state, 15.01, REACH, true, false, false)).is_equal(RETURN)
		assert_int(_brain.next_state(state, 15.0, REACH, true, false, false)).is_equal(CHASE)
		# No living target.
		assert_int(_brain.next_state(state, INF, REACH, true, false, false)).is_equal(RETURN)


func test_waits_for_the_weapon_then_chases_then_attacks() -> void:
	assert_int(_brain.next_state(ALERT, 5.0, REACH, false, false, false)).is_equal(ALERT)
	assert_int(_brain.next_state(ALERT, 5.0, REACH, true, false, false)).is_equal(CHASE)
	assert_int(_brain.next_state(CHASE, REACH, REACH, true, false, false)).is_equal(CHASE)
	assert_int(_brain.next_state(CHASE, REACH * 0.85, REACH, true, false, false)).is_equal(ATTACK)
	# Stays until it is out of the whole reach, and never leaves mid-swing.
	assert_int(_brain.next_state(ATTACK, REACH, REACH, true, false, false)).is_equal(ATTACK)
	assert_int(_brain.next_state(ATTACK, REACH + 0.01, REACH, true, false, false)).is_equal(CHASE)
	assert_int(_brain.next_state(ATTACK, 99.0, REACH, true, true, false)).is_equal(ATTACK)
	assert_int(_brain.next_state(ATTACK, 1.0, REACH, false, false, false)).is_equal(ALERT)


func test_returns_until_home() -> void:
	assert_int(_brain.next_state(RETURN, 9.0, REACH, true, false, false)).is_equal(RETURN)
	assert_int(_brain.next_state(RETURN, 9.0, REACH, true, false, true)).is_equal(IDLE)


func test_can_swing_needs_reach_aim_stamina_and_the_pause() -> void:
	assert_bool(_brain.can_swing(1.4, 1.4, true, false, false, 0.0)).is_true()
	assert_bool(_brain.can_swing(1.41, 1.4, true, false, false, 0.0)).is_false()
	assert_bool(_brain.can_swing(1.0, 1.4, false, false, false, 0.0)).is_false()
	assert_bool(_brain.can_swing(1.0, 1.4, true, true, false, 0.0)).is_false()
	assert_bool(_brain.can_swing(1.0, 1.4, true, false, true, 0.0)).is_false()
	assert_bool(_brain.can_swing(1.0, 1.4, true, false, false, 0.1)).is_false()


func test_moves_in_world_space_towards_the_target() -> void:
	_npc.weapon_visual.draw(false)
	_brain.state = CHASE
	for direction: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3(1, 0, -1).normalized()]:
		_target.global_position = _npc.global_position + direction * 5.0
		_brain.tick(STEP)
		assert_float(_brain.get_view_yaw()).is_equal(0.0)
		(
			assert_vector(
				MovementComponent.input_to_world(_brain.get_move_input(), _brain.get_view_yaw())
			)
			. is_equal_approx(direction, Vector3.ONE * 0.001)
		)
		assert_vector(_brain.get_aim()).is_equal_approx(direction, Vector3.ONE * 0.001)


func test_stands_still_far_from_the_target() -> void:
	_target.global_position = Vector3(8.5, 0, 0)
	_step(30)
	assert_int(_brain.state).is_equal(IDLE)
	assert_vector(_npc.global_position).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.01)
	assert_bool(_npc.weapon_visual.drawn).is_false()


func test_notices_from_behind_and_draws_with_the_toggle_button() -> void:
	_npc.facing.face_towards(Vector3.LEFT)
	_target.global_position = Vector3(7.5, 0, 0)
	_brain.tick(STEP)
	assert_int(_brain.state).is_equal(ALERT)
	assert_bool(_brain.is_toggle_weapon_pressed()).is_true()
	assert_vector(_brain.get_move_input()).is_equal(Vector2.ZERO)
	_step(1)
	assert_bool(_brain.is_toggle_weapon_pressed()).is_false()
	_step(180)
	assert_bool(_npc.weapon_visual.drawn).is_true()
	assert_array(_kinds).is_not_empty()


func test_fists_need_no_drawing() -> void:
	_npc.equipment.unequip(EquipmentComponent.Slot.MAIN_HAND)
	_target.global_position = Vector3(5, 0, 0)
	_brain.tick(STEP)
	_brain.tick(STEP)
	assert_int(_brain.state).is_equal(CHASE)
	assert_bool(_brain.is_toggle_weapon_pressed()).is_false()


func test_no_swing_out_of_reach() -> void:
	_npc.weapon_visual.draw(false)
	_brain.state = CHASE
	_target.global_position = Vector3(4, 0, 0)
	while _brain.state == CHASE:
		assert_bool(_brain.is_attack_held()).is_false()
		assert_array(_kinds).is_empty()
		_step()
	var distance := NpcController.flat_distance(_npc.global_position, _target.global_position)
	assert_int(_brain.state).is_equal(ATTACK)
	assert_float(distance).is_less_equal(SWORD.hit_radius)


func test_only_light_taps_with_a_pause_between_swings() -> void:
	_engage()
	var finished: Array[float] = []
	var starts: Array[float] = []
	var time := [0.0]
	var held := 0.0
	var longest := 0.0
	_npc.attack.attack_started.connect(func(_k: int) -> void: starts.append(time[0]))
	_npc.attack.attack_finished.connect(func() -> void: finished.append(time[0]))
	for i in 360:
		_step()
		time[0] += STEP
		held = held + STEP if _brain.is_attack_held() else 0.0
		longest = maxf(longest, held)
	assert_int(_kinds.size()).is_greater(2)
	for kind in _kinds:
		assert_int(kind).is_equal(WeaponComponent.AttackKind.LIGHT)
	assert_float(longest).is_less(_npc.attack.hold_threshold * 0.6)
	for i in range(1, starts.size()):
		assert_float(starts[i] - finished[i - 1]).is_greater_equal(_brain.attack_pause - 0.001)


func test_a_long_tap_setting_is_still_a_light_attack() -> void:
	_brain.tap_time = 5.0
	_engage()
	_step(60)
	assert_array(_kinds).contains_exactly([WeaponComponent.AttackKind.LIGHT])


func test_aims_before_swinging() -> void:
	_engage()
	_npc.facing.face_towards(Vector3.LEFT)
	_brain.tick(STEP)
	assert_int(_brain.state).is_equal(ATTACK)
	assert_bool(_brain.is_attack_held()).is_false()
	_step(1)
	assert_vector(_npc.facing.aim_vector).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.001)
	assert_bool(_brain.is_attack_held()).is_true()


func test_no_attack_while_exhausted() -> void:
	_engage()
	_npc.stamina.drain(1000.0)
	for i in 20:
		_step()
		assert_bool(_brain.is_attack_held()).is_false()
	assert_array(_kinds).is_empty()
	_npc.stamina.restore(100.0)
	_step(10)
	assert_int(_kinds.size()).is_equal(1)


func test_lost_target_means_holster_and_walk_home() -> void:
	_target.global_position = Vector3(8, 0, 0)
	while _brain.state != CHASE:
		_step()
	_step(100)
	assert_float(_npc.global_position.x).is_greater(5.0)
	_target.global_position = Vector3(40, 0, 0)
	# It may have to finish a swing first.
	for i in 90:
		_step()
		if _brain.state == RETURN:
			break
	assert_int(_brain.state).is_equal(RETURN)
	_step(300)
	assert_int(_brain.state).is_equal(IDLE)
	assert_bool(_npc.weapon_visual.drawn).is_false()
	(
		assert_float(NpcController.flat_distance(_npc.global_position, _brain.home_position))
		. is_less_equal(_brain.home_tolerance + 0.2)
	)


func test_ignores_everyone_but_the_player_group_and_the_dead() -> void:
	_target.remove_from_group(&"player")
	var other: Character = auto_free(NPC.instantiate())
	add_child(other)
	other.set_physics_process(false)
	other.controller.set_physics_process(false)
	other.global_position = Vector3(2, 0, 0)
	_brain.tick(STEP)
	assert_object(_brain.target).is_null()
	var player: VoidCreature = auto_free(PLAYER.instantiate())
	add_child(player)
	player.set_physics_process(false)
	player.global_position = Vector3(0, 0, 3)
	_brain.tick(STEP)
	assert_object(_brain.target).is_same(player)
	assert_int(_brain.state).is_equal(ALERT)
	player.health.take_damage(10000.0)
	_brain.tick(STEP)
	assert_object(_brain.target).is_null()
	assert_int(_brain.state).is_equal(RETURN)


func test_dead_npc_lets_go_of_everything() -> void:
	_engage()
	_step(1)
	_npc.health.take_damage(10000.0)
	_brain.tick(STEP)
	assert_bool(_brain.is_attack_held()).is_false()
	assert_vector(_brain.get_move_input()).is_equal(Vector2.ZERO)
	assert_object(_brain.get_aim()).is_null()
	assert_int(_brain.state).is_equal(IDLE)


func test_state_changes_are_reported() -> void:
	var seen: Array = []
	_brain.state_changed.connect(func(from: int, to: int) -> void: seen.append([from, to]))
	_target.global_position = Vector3(5, 0, 0)
	_brain.tick(STEP)
	_brain.tick(STEP)
	assert_array(seen).is_equal([[IDLE, ALERT]])


# --- Defence -------------------------------------------------------------------

const SHIELD := preload("res://items/shields/wooden_shield.tres")


## Engaged, facing the target, not about to swing: ready to hear one coming.
func _ready_to_parry() -> void:
	_brain.parry_chance = 1.0
	_brain.parry_jitter = 0.0
	_engage()
	_npc.facing.face_towards(Vector3.RIGHT)
	_brain._pause_left = 100.0
	_brain.tick(STEP)
	assert_int(_brain.state).is_equal(ATTACK)


## Seconds of ticks until the block button goes down (INF if it never does
## within [param limit]).
func _time_to_block(limit: float = 1.0) -> float:
	var time := 0.0
	while time < limit:
		_brain.tick(STEP)
		time += STEP
		if _brain.is_block_held():
			return time
	return INF


func test_parry_press_aims_at_the_middle_of_the_perfect_window() -> void:
	_ready_to_parry()
	_brain.on_target_strike_in(0.3)
	var expected := 0.3 - SWORD.perfect_parry_window / 2.0
	assert_float(_time_to_block()).is_equal_approx(expected, STEP + 0.001)
	# A tap: let go again soon after.
	_brain.tick(_brain.parry_tap_time + STEP)
	assert_bool(_brain.is_block_held()).is_false()


func test_parry_press_delay_keeps_jitter_and_reaction_time() -> void:
	_brain.reaction_time = 0.18
	assert_float(_brain.get_parry_press_delay(0.3, 0.1, 0.02)).is_equal_approx(0.27, 0.0001)
	assert_float(_brain.get_parry_press_delay(0.2, 0.1, -0.05)).is_equal_approx(0.18, 0.0001)
	assert_float(_brain.get_parry_press_delay(0.17, 0.1, 0.0)).is_equal(-1.0)


func test_no_parry_for_swings_faster_than_reaction() -> void:
	_ready_to_parry()
	_brain.on_target_strike_in(_brain.reaction_time - 0.01)
	assert_float(_time_to_block()).is_equal(INF)


func test_zero_parry_chance_never_parries() -> void:
	_ready_to_parry()
	_brain.parry_chance = 0.0
	for i in 20:
		_brain.on_target_strike_in(0.3)
	assert_float(_time_to_block()).is_equal(INF)


func test_no_parry_when_the_target_is_out_of_reach_or_behind() -> void:
	_ready_to_parry()
	_target.global_position = _npc.global_position + Vector3(-1, 0, 0)
	_brain.on_target_strike_in(0.3)
	assert_bool(_brain.is_parry_planned()).is_false()
	_target.global_position = _npc.global_position + Vector3(5, 0, 0)
	_brain.on_target_strike_in(0.3)
	assert_bool(_brain.is_parry_planned()).is_false()


func test_listens_to_a_real_targets_swings() -> void:
	_target.remove_from_group(&"player")
	var player: VoidCreature = auto_free(PLAYER.instantiate())
	add_child(player)
	player.set_physics_process(false)
	_npc.weapon_visual.draw(false)
	# In reach of its fists.
	player.global_position = _npc.global_position + Vector3(0.8, 0, 0)
	_brain.parry_chance = 1.0
	_brain.parry_jitter = 0.0
	_npc.facing.face_towards(Vector3.RIGHT)
	_brain._pause_left = 100.0
	_brain.tick(STEP)
	assert_object(_brain.target).is_same(player)
	player.attack.strike_in.emit(0.3)
	assert_bool(_brain.is_parry_planned()).is_true()


func test_perfect_parry_shortens_the_next_pause() -> void:
	_engage()
	_brain._pause_left = 5.0
	_npc.parry.parried.emit(HitData.new(), false)
	assert_float(_brain._pause_left).is_equal(5.0)
	_npc.parry.parried.emit(HitData.new(), true)
	assert_float(_brain._pause_left).is_equal(_brain.punish_pause)


func test_shield_npc_guards_between_swings_and_lowers_it_to_swing() -> void:
	_npc.off_hand.equip(SHIELD)
	_brain.block_chance = 1.0
	_engage()
	var guarded := [false]
	var held_at_swing := [false]
	_npc.attack.attack_started.connect(
		func(_k: int) -> void:
			if _brain.is_block_held():
				held_at_swing[0] = true
	)
	for i in 360:
		_step()
		if _npc.off_hand.blocking:
			guarded[0] = true
	assert_bool(guarded[0]).is_true()
	assert_int(_kinds.size()).is_greater(1)
	assert_bool(held_at_swing[0]).is_false()


func test_shield_npc_drops_the_guard_when_tired() -> void:
	_npc.off_hand.equip(SHIELD)
	_brain.block_chance = 1.0
	_brain._pause_left = 100.0
	_engage()
	_step(5)
	assert_bool(_brain.is_block_held()).is_true()
	_npc.stamina.current_stamina = _npc.stamina.max_stamina * 0.2
	_step(1)
	assert_bool(_brain.is_block_held()).is_false()


func test_stunned_npc_lets_go_of_every_button_and_keeps_its_state() -> void:
	_npc.off_hand.equip(SHIELD)
	_brain.block_chance = 1.0
	_brain._pause_left = 100.0
	_engage()
	_step(5)
	assert_bool(_brain.is_block_held()).is_true()
	_brain._attack_held = true
	_brain._parry_press_in = 0.2
	_npc.stun.stun(1.0)
	_brain.tick(STEP)
	assert_bool(_brain.is_block_held()).is_false()
	assert_bool(_brain.is_attack_held()).is_false()
	assert_bool(_brain.is_parry_planned()).is_false()
	assert_vector(_brain.get_move_input()).is_equal(Vector2.ZERO)
	assert_int(_brain.state).is_equal(ATTACK)
