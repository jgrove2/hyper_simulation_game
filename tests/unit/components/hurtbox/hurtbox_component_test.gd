extends GdUnitTestSuite
## HurtboxComponent: hits through armor into health, stuns, knockback, parries and blocks.

var _health: HealthComponent
var _hurtbox: HurtboxComponent


func before_test() -> void:
	_health = HealthComponent.new()
	_health.injury_ratio = 0.0
	_hurtbox = HurtboxComponent.new()
	_hurtbox.health = _health
	add_child(_health)
	add_child(_hurtbox)


func after_test() -> void:
	_hurtbox.free()
	_health.free()


func _hit(amount: float) -> HitData:
	var hit := HitData.new()
	hit.amount = amount
	return hit


func test_hit_damages_health() -> void:
	assert_float(_hurtbox.receive_hit(_hit(20.0))).is_equal(20.0)
	assert_float(_health.current_health).is_equal(80.0)


func test_armor_is_applied() -> void:
	_hurtbox.armor = 5.0
	_hurtbox.receive_hit(_hit(20.0))
	assert_float(_health.current_health).is_equal(85.0)


func test_stun_signal() -> void:
	var stuns: Array[float] = []
	_hurtbox.stunned.connect(func(d: float) -> void: stuns.append(d))
	var hit := _hit(1.0)
	_hurtbox.receive_hit(hit)
	hit.stun_duration = 0.4
	_hurtbox.receive_hit(hit)
	assert_array(stuns).contains_exactly([0.4])


func test_knockback_signal() -> void:
	var pushes: Array[float] = []
	_hurtbox.knocked_back.connect(func(s: float, _src: Node) -> void: pushes.append(s))
	var hit := _hit(1.0)
	hit.knockback = 2.5
	_hurtbox.receive_hit(hit)
	assert_array(pushes).contains_exactly([2.5])


func test_dead_target_ignores_hits() -> void:
	_health.take_damage(100.0)
	var received := [0]
	_hurtbox.hit_received.connect(func(_h: HitData, _d: float) -> void: received[0] += 1)
	assert_float(_hurtbox.receive_hit(_hit(10.0))).is_equal(0.0)
	assert_int(received[0]).is_equal(0)


# --- Parry and block -----------------------------------------------------------

const SWORD := preload("res://items/weapons/generic_sword.tres")
const SHIELD := preload("res://items/shields/wooden_shield.tres")


## A body at the origin facing -Z, with a parry (sword) and a raised shield
## wired into the hurtbox. Returns the attacker in front of it.
func _guarded(parry: bool, shield: bool) -> Node3D:
	var body: Node3D = auto_free(Node3D.new())
	add_child(body)
	var facing: FacingComponent = auto_free(FacingComponent.new())
	body.add_child(facing)
	facing.face_towards(Vector3.FORWARD)
	if parry:
		var weapon: WeaponComponent = auto_free(WeaponComponent.new())
		weapon.equip(SWORD)
		body.add_child(weapon)
		_hurtbox.parry = auto_free(ParryComponent.new())
		_hurtbox.parry.weapon = weapon
		_hurtbox.parry.facing = facing
		_hurtbox.parry.wielder = body
		body.add_child(_hurtbox.parry)
		_hurtbox.parry.update(true, 0.0)
	if shield:
		_hurtbox.off_hand = auto_free(OffHandComponent.new())
		_hurtbox.off_hand.facing = facing
		_hurtbox.off_hand.wielder = body
		body.add_child(_hurtbox.off_hand)
		_hurtbox.off_hand.equip(SHIELD)
		_hurtbox.off_hand.set_blocking(true)
	var attacker: Node3D = auto_free(Node3D.new())
	add_child(attacker)
	attacker.global_position = Vector3(0, 0, -1)
	return attacker


func _nasty_hit(source: Node) -> HitData:
	var hit := _hit(20.0)
	hit.source = source
	hit.stun_duration = 0.5
	hit.knockback = 2.0
	return hit


func _record(hit_signals: Dictionary) -> void:
	hit_signals.stuns = []
	hit_signals.pushes = []
	hit_signals.parried = []
	_hurtbox.stunned.connect(func(d: float) -> void: hit_signals.stuns.append(d))
	_hurtbox.knocked_back.connect(func(s: float, _src: Node) -> void: hit_signals.pushes.append(s))
	_hurtbox.hit_parried.connect(func(h: HitData) -> void: hit_signals.parried.append(h))


func test_parried_hit_does_nothing_and_is_marked() -> void:
	var attacker := _guarded(true, false)
	var seen := {}
	_record(seen)
	var hit := _nasty_hit(attacker)
	assert_float(_hurtbox.receive_hit(hit)).is_equal(0.0)
	assert_float(_health.current_health).is_equal(_health.max_health)
	assert_array(seen.stuns).is_empty()
	assert_array(seen.pushes).is_empty()
	assert_array(seen.parried).contains_exactly([hit])
	assert_bool(hit.parried).is_true()
	assert_bool(hit.perfect_parry).is_true()


func test_sourceless_hit_is_never_parried() -> void:
	_guarded(true, false)
	var hit := _nasty_hit(null)
	_hurtbox.receive_hit(hit)
	assert_bool(hit.parried).is_false()
	assert_float(_health.current_health).is_equal(_health.max_health - 20.0)


func test_blocked_hit_has_no_stun_and_less_knockback() -> void:
	var attacker := _guarded(false, true)
	var seen := {}
	_record(seen)
	var hit := _nasty_hit(attacker)
	_hurtbox.receive_hit(hit)
	assert_bool(hit.blocked).is_true()
	assert_float(_health.current_health).is_equal_approx(_health.max_health - 6.0, 0.001)
	assert_array(seen.stuns).is_empty()
	assert_array(seen.pushes).has_size(1)
	assert_float(seen.pushes[0]).is_equal_approx(2.0 * (1.0 - SHIELD.damage_reduction), 0.001)
	# The hit itself is unchanged for anyone else it reaches.
	assert_float(hit.knockback).is_equal(2.0)


func test_unblocked_hit_from_behind_still_stuns() -> void:
	var attacker := _guarded(false, true)
	attacker.global_position = Vector3(0, 0, 1)
	var seen := {}
	_record(seen)
	var hit := _nasty_hit(attacker)
	_hurtbox.receive_hit(hit)
	assert_bool(hit.blocked).is_false()
	assert_array(seen.stuns).contains_exactly([0.5])
	assert_array(seen.pushes).contains_exactly([2.0])


func test_height_on_the_body_from_a_world_point() -> void:
	var hurtbox := HurtboxComponent.new()
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.25
	capsule.height = 1.5
	shape.shape = capsule
	shape.position.y = 0.75
	hurtbox.add_child(shape)
	add_child(hurtbox)
	assert_vector(hurtbox.get_vertical_span()).is_equal_approx(Vector2(0, 1.5), Vector2.ONE * 0.001)
	assert_int(hurtbox.get_height_at(Vector3(0, 1.4, 0))).is_equal(HitData.Height.HIGH)
	assert_int(hurtbox.get_height_at(Vector3(0, 0.9, 0))).is_equal(HitData.Height.MID)
	assert_int(hurtbox.get_height_at(Vector3(0, 0.3, 0))).is_equal(HitData.Height.LOW)
	hurtbox.free()
	# Without a shape: the fallback.
	var bare := HurtboxComponent.new()
	add_child(bare)
	assert_int(bare.get_height_at(Vector3(0, 9, 0), HitData.Height.LOW)).is_equal(HitData.Height.LOW)
	bare.free()
