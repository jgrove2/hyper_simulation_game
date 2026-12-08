extends GdUnitTestSuite
## Weapon-contact hitboxes on real void bodies, running in real time (the
## clip, the skeleton and the physics all have to move for the blade to):
## a sword hurts what its blade touches, a raised shield in the way takes
## it, and a body out of the blade's reach is not hit at all.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const SPEAR := preload("res://items/weapons/generic_spear.tres")
const HALBERD := preload("res://items/weapons/generic_halberd.tres")
const SHIELD := preload("res://items/shields/wooden_shield.tres")
const SupportGrip := preload("res://components/visuals/two_handed_grip_modifier.gd")

var _hits: Array[HitData] = []
## Where the victim stood as each hit landed (knock-back moves it after).
var _stood: Array[Vector3] = []
var _floor: StaticBody3D


func before_test() -> void:
	_hits.clear()
	_stood.clear()
	_floor = auto_free(StaticBody3D.new())
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(20, 1, 20)
	shape.position.y = -0.5
	_floor.add_child(shape)
	add_child(_floor)


## A void at [param at] aiming along [param aim], with a weapon equipped.
func _void(
	at: Vector3, aim: Vector3, data: WeaponData = SWORD, draw_weapon: bool = true
) -> VoidCreature:
	var creature: VoidCreature = auto_free(VOID.instantiate())
	# Placed before it enters the world: spawned on another body the physics
	# would stand one on the other's head.
	creature.position = at
	var brain := EntityController.new()
	brain.name = "Controller"
	creature.add_child(brain)
	creature.controller = brain
	brain.aim_override = aim
	add_child(creature)
	creature.weapon.known_skills = [data.required_skill]
	creature.weapon.equip(data)
	if draw_weapon:
		creature.weapon_visual.draw(false)
	return creature


func _victim(distance: float, shield: bool = false) -> VoidCreature:
	var victim := _void(Vector3(distance, 0, 0), Vector3.LEFT)
	victim.health.max_health = 10000.0
	victim.health.reset()
	if shield:
		victim.off_hand.equip(SHIELD)
	victim.hurtbox.hit_received.connect(
		func(hit: HitData, _d: float) -> void:
			_hits.append(hit)
			_stood.append(victim.global_position)
	)
	return victim


func _frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## A light swing (the second of the combo: it crosses the whole front).
func _swing(attacker: VoidCreature) -> void:
	var animator := attacker.get_node("CombatAnimator") as CombatAnimator
	animator.light_index = 1
	animator._idle_time = 0.0
	attacker.controller.attack_override = true
	await _frames(3)
	attacker.controller.attack_override = false
	await _frames(50)


func test_the_blade_hurts_the_body_it_touches_at_the_contact() -> void:
	var attacker := _void(Vector3.ZERO, Vector3.RIGHT)
	var victim := _victim(0.95)
	await _frames(20)
	await _swing(attacker)
	assert_int(_hits.size()).is_equal(1)
	var hit := _hits[0]
	assert_bool(hit.has_contact).is_true()
	assert_bool(hit.blocked).is_false()
	assert_float(victim.health.current_health).is_less(victim.health.max_health)
	# On the body: near its axis, at the hurtbox's height.
	var flat := Vector2(hit.contact_point.x - _stood[0].x, hit.contact_point.z - _stood[0].z)
	assert_float(flat.length()).is_less(0.35)
	assert_float(hit.contact_point.y).is_between(0.0, 1.6)


func test_a_raised_shield_in_the_way_blocks_the_blade() -> void:
	var attacker := _void(Vector3.ZERO, Vector3.RIGHT)
	var victim := _victim(1.0, true)
	await _frames(20)
	# Past the parry window the press opens: a plain block.
	victim.controller.block_override = true
	await _frames(30)
	assert_bool(victim.off_hand.blocking).is_true()
	await _swing(attacker)
	assert_int(_hits.size()).is_equal(1)
	assert_bool(_hits[0].struck_shield).is_true()
	assert_bool(_hits[0].blocked).is_true()


func test_out_of_the_blades_reach_nothing_is_hit() -> void:
	var attacker := _void(Vector3.ZERO, Vector3.RIGHT)
	_victim(1.6)
	await _frames(20)
	await _swing(attacker)
	assert_array(_hits).is_empty()


func test_a_drawn_spear_thrusts_and_hits_at_polearm_range() -> void:
	var attacker := _void(Vector3.ZERO, Vector3.RIGHT, SPEAR, false)
	_victim(1.5)
	await _frames(20)
	# The first press draws an equipped weapon. The second gives a light attack.
	attacker.controller.attack_override = true
	await _frames(3)
	attacker.controller.attack_override = false
	await _frames(8)
	assert_bool(attacker.weapon_visual.drawn).is_true()
	assert_array(_hits).is_empty()
	attacker.controller.attack_override = true
	await _frames(3)
	attacker.controller.attack_override = false
	await _frames(3)
	assert_str(String(attacker.visual.get_action_clip())).is_equal("polearm_thrust")
	await _frames(45)
	assert_int(_hits.size()).is_equal(1)
	if not _hits.is_empty():
		assert_bool(_hits[0].has_contact).is_true()
		assert_int(_hits[0].damage_type).is_equal(DamageType.Kind.PIERCE)


func test_a_shield_leaves_the_spears_charged_thrust_intact() -> void:
	var attacker := _void(Vector3.ZERO, Vector3.RIGHT, SPEAR)
	attacker.off_hand.equip(SHIELD)
	_victim(1.5)
	await _frames(20)
	attacker.controller.attack_override = true
	await _frames(60)
	assert_str(String(attacker.visual.get_action_clip())).is_equal("spear_heavy_thrust")
	assert_array(_hits).is_empty()
	attacker.controller.attack_override = false
	await _frames(65)
	assert_int(_hits.size()).is_equal(1)
	if not _hits.is_empty():
		assert_bool(_hits[0].is_heavy).is_true()
		assert_bool(_hits[0].has_contact).is_true()


func test_halberd_thrust_hits_ahead_and_heavy_sweep_hits_to_the_side() -> void:
	var attacker := _void(Vector3.ZERO, Vector3.RIGHT, HALBERD)
	var skeleton := attacker.visual.get_simulation_skeleton()
	var grip := skeleton.get_node("SupportGrip") as SupportGrip
	var left_hand := skeleton.find_bone(&"LeftHand")
	var grip_gaps: Array[float] = []
	grip.modification_processed.connect(func() -> void:
		# The left hand may slide down the shaft (grip.slide) but stays on it.
		var shaft := skeleton.get_bone_global_pose(grip.main_hand) * grip.weapon_node.transform
		var slid := Transform3D(Basis.IDENTITY, Vector3.DOWN * grip.slide)
		var expected := (shaft * slid * grip.support_grip).origin
		var hand := skeleton.get_bone_global_pose(left_hand) * grip.wrist_to_grip
		grip_gaps.append(hand.origin.distance_to(expected))
	)
	var front := _victim(1.5)
	var side := _void(Vector3(1.15, 0, -0.70), Vector3.LEFT)
	var side_hits: Array[HitData] = []
	side.hurtbox.hit_received.connect(func(hit: HitData, _d: float) -> void: side_hits.append(hit))
	await _frames(20)
	attacker.controller.attack_override = true
	await _frames(3)
	attacker.controller.attack_override = false
	await _frames(3)
	assert_str(String(attacker.visual.get_action_clip())).is_equal("halberd_thrust")
	await _frames(55)
	assert_int(_hits.size()).is_equal(1)
	if not _hits.is_empty():
		assert_bool(_hits[0].has_contact).is_true()
	assert_array(side_hits).is_empty()
	front.queue_free()
	attacker.controller.attack_override = true
	await _frames(66)
	assert_str(String(attacker.visual.get_action_clip())).is_equal("halberd_heavy_sweep")
	assert_array(side_hits).is_empty()
	attacker.controller.attack_override = false
	await _frames(70)
	assert_int(side_hits.size()).is_equal(1)
	if not side_hits.is_empty():
		assert_bool(side_hits[0].is_heavy).is_true()
		assert_bool(side_hits[0].has_contact).is_true()
	assert_bool(grip_gaps.is_empty()).is_false()
	if not grip_gaps.is_empty():
		assert_float(grip_gaps.max()).is_less(0.02)


func test_the_spears_shaft_stays_out_of_the_body_through_its_attacks() -> void:
	await _assert_shaft_clears_body(SPEAR)


func test_the_halberds_shaft_stays_out_of_the_body_through_its_attacks() -> void:
	await _assert_shaft_clears_body(HALBERD)


func test_published_greatsword_cuts_and_maintains_its_support_grip() -> void:
	var data := WeaponCatalog.find(&"greatsword")
	assert_object(data).is_not_null()
	var attacker := _void(Vector3.ZERO, Vector3.RIGHT, data)
	var victim := _victim(1.1)
	var skeleton := attacker.visual.get_simulation_skeleton()
	var grip := skeleton.get_node("SupportGrip") as SupportGrip
	var left_hand := skeleton.find_bone(&"LeftHand")
	var gaps: Array[float] = []
	grip.modification_processed.connect(func() -> void:
		var right := skeleton.get_bone_global_pose(grip.main_hand)
		var shaft := right * grip.weapon_node.transform
		var slide := Transform3D(Basis.IDENTITY, Vector3.DOWN * grip.slide)
		var left_palm := skeleton.get_bone_global_pose(left_hand) * grip.wrist_to_grip
		gaps.append(left_palm.origin.distance_to((shaft * slide * grip.support_grip).origin))
	)
	await _frames(24)
	await _swing(attacker)
	assert_int(_hits.size()).is_equal(1)
	if not _hits.is_empty():
		assert_bool(_hits[0].has_contact).is_true()
	assert_bool(gaps.is_empty()).is_false()
	if not gaps.is_empty():
		assert_float(gaps.max()).is_less(0.04)

	_hits.clear()
	victim.global_position = Vector3(1.1, 0, 0)
	victim.movement.clear_knockback()
	attacker.controller.attack_override = true
	await _frames(64)
	assert_str(String(attacker.visual.get_action_clip())).is_equal("greatsword_overhead")
	attacker.controller.attack_override = false
	await _frames(68)
	assert_int(_hits.size()).is_equal(1)
	if not _hits.is_empty():
		assert_bool(_hits[0].has_contact).is_true()
		assert_bool(_hits[0].is_heavy).is_true()


## A light thrust then a charged heavy: the shaft, butt to tip, never comes
## nearer the spine (hips to neck) than the torso's half width.
func _assert_shaft_clears_body(data: WeaponData) -> void:
	var attacker := _void(Vector3.ZERO, Vector3.RIGHT, data)
	var skeleton := attacker.visual.get_simulation_skeleton()
	var weapon: Node3D
	for node in attacker.weapon_visual.get_weapon_nodes():
		if skeleton.is_ancestor_of(node):
			weapon = node
	var extent := WeaponVisualComponent.mesh_extent(weapon)
	var hand := skeleton.find_bone(data.hand_bone)
	var hips := skeleton.find_bone(&"Hips")
	var neck := skeleton.find_bone(&"Neck")
	var gaps: Array[float] = []
	# Measured once the drawn weapon has settled into the ready pose.
	await _frames(20)
	skeleton.skeleton_updated.connect(func() -> void:
		var shaft := skeleton.get_bone_global_pose(hand) * weapon.transform
		var closest := Geometry3D.get_closest_points_between_segments(
			shaft * Vector3(0, extent.position.y, 0), shaft * Vector3(0, extent.end.y, 0),
			skeleton.get_bone_global_pose(hips).origin, skeleton.get_bone_global_pose(neck).origin
		)
		gaps.append(closest[0].distance_to(closest[1]))
	)
	attacker.controller.attack_override = true
	await _frames(3)
	attacker.controller.attack_override = false
	await _frames(50)
	attacker.controller.attack_override = true
	await _frames(60)
	attacker.controller.attack_override = false
	await _frames(70)
	assert_bool(gaps.size() > 150).is_true()
	assert_float(gaps.min()).override_failure_message(
		"%s shaft came %.3f m from the spine" % [data.id, gaps.min()]
	).is_greater(0.14)
