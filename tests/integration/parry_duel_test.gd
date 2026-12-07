extends GdUnitTestSuite
## Real bodies parrying real swings: two sword voids, then the player and the
## Test Swordsman both ways round. Stepped by hand at 60 steps a second; the
## physics space is only needed for the hitbox query.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const PLAYER := preload("res://entities/characters/player/player.tres")
const SWORDSMAN := preload("res://tests/fixtures/void_swordsman.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const STEP := 1.0 / 60.0

var _bodies: Array[Creature] = []


func before_test() -> void:
	_bodies.clear()


func after_test() -> void:
	# Hit-stops are per body: the game's clock is never touched.
	assert_float(Engine.time_scale).is_equal(1.0)


## A sword void at [param at], driven by a bare EntityController, aiming at
## [param aim].
func _duelist(at: Vector3, aim: Vector3) -> VoidCreature:
	var creature: VoidCreature = auto_free(VOID.instantiate())
	add_child(creature)
	_prepare(creature, at)
	var brain: EntityController = auto_free(EntityController.new())
	creature.add_child(brain)
	creature.controller = brain
	brain.aim_override = aim
	creature.weapon.known_skills = [&"swords"]
	creature.weapon.equip(SWORD)
	creature.weapon_visual.draw(false)
	return creature


func _prepare(creature: Creature, at: Vector3) -> void:
	creature.set_physics_process(false)
	creature.stamina.set_physics_process(false)
	creature.stun.set_physics_process(false)
	creature.movement.gravity = 0.0
	creature.global_position = at
	# Stepped by hand, the skeleton never updates its attachments: swings
	# land as area strikes (weapon_contact_test covers the tracked blade).
	if creature is VoidCreature:
		(creature as VoidCreature).hitbox.track_weapon = false
	_bodies.append(creature)


func _step(count: int = 1) -> void:
	for i in count:
		for body in _bodies:
			body.global_position.y = 0.0
			body._physics_process(STEP)
			body.stamina.tick(STEP)
			body.stun.tick(STEP)
			if body is VoidCreature:
				(body as VoidCreature).weapon_visual._process(STEP)
			if body.controller is NpcController:
				(body.controller as NpcController).tick(STEP)


## Steps until [param condition] holds (at most [param limit] seconds).
## Returns the seconds it took, or INF.
func _step_until(condition: Callable, limit: float = 3.0) -> float:
	var time := 0.0
	while time < limit:
		_step()
		time += STEP
		if condition.call():
			return time
	return INF


## Taps attack on [param attacker] (a light swing) and presses block on
## [param defender] so the strike lands [param before_strike] seconds after
## the press. Returns the hit the attacker struck with.
func _swing_and_press(
	attacker: VoidCreature, defender: VoidCreature, before_strike: float
) -> HitData:
	var struck: Array[HitData] = []
	var on_parried := func(hit: HitData) -> void: struck.append(hit)
	attacker.attack.parried.connect(on_parried)
	var hits: Array[HitData] = []
	defender.hurtbox.hit_received.connect(func(hit: HitData, _d: float) -> void: hits.append(hit))
	attacker.controller.attack_override = true
	_step()
	attacker.controller.attack_override = false
	_step()  # released: the light swing starts
	assert_bool(attacker.attack.is_attacking()).is_true()
	var strike_in := SWORD.light_strike_time - attacker.attack.phase_time
	_step(int(round((strike_in - before_strike) / STEP)))
	defender.controller.block_override = true
	_step_until(
		func() -> bool: return attacker.attack.phase != MeleeAttackComponent.Phase.WINDUP, 1.0
	)
	defender.controller.block_override = false
	if not struck.is_empty():
		return struck[0]
	return hits[0] if not hits.is_empty() else null


func _await_physics() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame


func test_normal_parry_takes_no_damage_and_leaves_the_attacker_free() -> void:
	var attacker := _duelist(Vector3.ZERO, Vector3.RIGHT)
	var defender := _duelist(Vector3(1, 0, 0), Vector3.LEFT)
	await _await_physics()
	_step()
	var hit := _swing_and_press(attacker, defender, 0.2)
	assert_object(hit).is_not_null()
	assert_bool(hit.parried).is_true()
	assert_bool(hit.perfect_parry).is_false()
	assert_float(defender.health.current_health).is_equal(defender.health.max_health)
	assert_bool(attacker.is_stunned()).is_false()
	assert_int(attacker.attack.phase).is_equal(MeleeAttackComponent.Phase.RECOVERY)


func test_perfect_parry_stuns_the_attacker_who_then_cannot_move() -> void:
	var attacker := _duelist(Vector3.ZERO, Vector3.RIGHT)
	var defender := _duelist(Vector3(1, 0, 0), Vector3.LEFT)
	await _await_physics()
	_step()
	var hit := _swing_and_press(attacker, defender, 0.05)
	assert_bool(hit.perfect_parry).is_true()
	assert_float(defender.health.current_health).is_equal(defender.health.max_health)
	assert_bool(attacker.is_stunned()).is_true()
	assert_int(attacker.attack.phase).is_equal(MeleeAttackComponent.Phase.READY)
	var start := attacker.global_position
	attacker.controller.move_override = Vector2(-1, 0)
	attacker.controller.attack_override = true
	_step(30)
	assert_float(attacker.global_position.distance_to(start)).is_less(0.001)
	assert_bool(attacker.attack.is_busy()).is_false()
	# Free again once the stun is over (the button has to be pressed anew).
	attacker.controller.attack_override = false
	_step(int(SWORD.perfect_parry_stun_duration / STEP))
	assert_bool(attacker.is_stunned()).is_false()
	_step(10)
	assert_float(attacker.global_position.distance_to(start)).is_greater(0.05)


func test_unparried_swing_still_hurts() -> void:
	var attacker := _duelist(Vector3.ZERO, Vector3.RIGHT)
	var defender := _duelist(Vector3(1, 0, 0), Vector3.LEFT)
	await _await_physics()
	_step()
	var hit := _swing_and_press(attacker, defender, -0.1)  # pressed too late
	assert_bool(hit.parried).is_false()
	assert_float(defender.health.current_health).is_less(defender.health.max_health)


# --- The player and the Test Swordsman ------------------------------------------


func _player(at: Vector3) -> VoidCreature:
	var player: VoidCreature = auto_free(PLAYER.instantiate())
	add_child(player)
	_prepare(player, at)
	var brain := player.controller
	brain.set_process_input(false)
	brain.move_override = Vector2.ZERO
	brain.attack_override = false
	brain.block_override = false
	brain.toggle_weapon_override = false
	brain.aim_override = Vector3.RIGHT
	player.weapon.known_skills = [&"swords"]
	player.weapon.equip(SWORD)
	player.weapon_visual.draw(false)
	return player


func _swordsman(at: Vector3) -> Character:
	var swordsman: Character = auto_free(SWORDSMAN.instantiate())
	swordsman.position = at
	add_child(swordsman)
	_prepare(swordsman, at)
	var brain := swordsman.controller as NpcController
	brain.set_physics_process(false)
	brain.agent.avoidance_enabled = false
	brain._uses_avoidance = false
	brain.rng.seed = 7
	swordsman.weapon_visual.draw(false)
	return swordsman


func test_swordsman_has_its_parry_habits() -> void:
	var swordsman := _swordsman(Vector3(1, 0, 0))
	var brain := swordsman.controller as NpcController
	assert_float(brain.parry_chance).is_equal(0.35)
	assert_float(brain.reaction_time).is_equal(0.15)
	assert_float(brain.parry_jitter).is_equal(0.05)


func test_player_perfect_parries_the_swordsman() -> void:
	var player := _player(Vector3.ZERO)
	var swordsman := _swordsman(Vector3(1, 0, 0))
	(swordsman.controller as NpcController).parry_chance = 0.0
	await _await_physics()
	# Press block 0.05 s before each of the swordsman's strikes.
	var press_at := [-1.0]
	swordsman.attack.strike_in.connect(func(seconds: float) -> void: press_at[0] = seconds - 0.05)
	var parries: Array[HitData] = []
	swordsman.attack.parried.connect(func(hit: HitData) -> void: parries.append(hit))
	var time := _step_until(
		func() -> bool:
			if press_at[0] >= 0.0:
				press_at[0] -= STEP
				player.controller.block_override = press_at[0] <= 0.0
			else:
				player.controller.block_override = false
			return not parries.is_empty()
	)
	assert_float(time).is_less(INF)
	assert_bool(parries[0].perfect_parry).is_true()
	assert_float(player.health.current_health).is_equal(player.health.max_health)
	assert_bool(swordsman.is_stunned()).is_true()
	assert_bool(swordsman.controller.is_attack_held()).is_false()


func test_swordsman_parries_the_player_and_punishes() -> void:
	var player := _player(Vector3.ZERO)
	var swordsman := _swordsman(Vector3(1, 0, 0))
	var brain := swordsman.controller as NpcController
	brain.parry_chance = 1.0
	brain.parry_jitter = 0.0
	brain._pause_left = 100.0  # no swing of its own before the player's
	await _await_physics()
	_step_until(func() -> bool: return brain.state == NpcController.State.ATTACK, 1.0)
	_step(5)
	var hits: Array[HitData] = []
	player.attack.parried.connect(func(hit: HitData) -> void: hits.append(hit))
	player.controller.attack_override = true
	_step()
	player.controller.attack_override = false
	_step_until(func() -> bool: return not hits.is_empty(), 1.0)
	assert_int(hits.size()).is_equal(1)
	assert_bool(hits[0].perfect_parry).is_true()
	assert_float(swordsman.health.current_health).is_equal(swordsman.health.max_health)
	assert_bool(player.is_stunned()).is_true()
	# The swordsman swings back quickly while the player can't move.
	assert_float(brain._pause_left).is_less_equal(brain.punish_pause)
	var health := player.health.current_health
	_step_until(func() -> bool: return player.health.current_health < health, 1.0)
	assert_float(player.health.current_health).is_less(health)
	assert_bool(player.is_stunned()).is_true()
