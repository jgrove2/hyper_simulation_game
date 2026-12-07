extends GdUnitTestSuite
## Weapon-contact hitboxes on real void bodies, running in real time (the
## clip, the skeleton and the physics all have to move for the blade to):
## a sword hurts what its blade touches, a raised shield in the way takes
## it, and a body out of the blade's reach is not hit at all.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const SHIELD := preload("res://items/shields/wooden_shield.tres")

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


## A void at [param at] aiming along [param aim], sword drawn.
func _void(at: Vector3, aim: Vector3) -> VoidCreature:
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
	creature.weapon.known_skills = [&"swords"]
	creature.weapon.equip(SWORD)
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
