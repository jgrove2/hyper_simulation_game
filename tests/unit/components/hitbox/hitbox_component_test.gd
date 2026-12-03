extends GdUnitTestSuite
## HitboxComponent: the reach and arc query and striking what it finds.

var _root: Node3D
var _hitbox: HitboxComponent


func before_test() -> void:
	_root = Node3D.new()
	add_child(_root)
	_hitbox = HitboxComponent.new()
	_root.add_child(_hitbox)


func after_test() -> void:
	_root.free()


func _hurtbox(at: Vector3) -> HurtboxComponent:
	var hurtbox := HurtboxComponent.new()
	hurtbox.collision_layer = 4
	hurtbox.collision_mask = 0
	hurtbox.health = HealthComponent.new()
	hurtbox.add_child(hurtbox.health)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.25
	capsule.height = 1.3
	shape.shape = capsule
	hurtbox.add_child(shape)
	_root.add_child(hurtbox)
	hurtbox.global_position = at
	return hurtbox


func _hit(amount: float) -> HitData:
	var hit := HitData.new()
	hit.amount = amount
	return hit


func test_arc_front_and_back() -> void:
	(
		assert_bool(
			HitboxComponent.is_in_arc(Vector3.ZERO, Vector3.FORWARD, Vector3(0, 0, -1), 120.0)
		)
		. is_true()
	)
	(
		assert_bool(
			HitboxComponent.is_in_arc(Vector3.ZERO, Vector3.FORWARD, Vector3(0, 0, 1), 120.0)
		)
		. is_false()
	)
	# 60 degrees off the aim is exactly the edge of a 120 degree arc.
	var edge := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(59.0))
	assert_bool(HitboxComponent.is_in_arc(Vector3.ZERO, Vector3.FORWARD, edge, 120.0)).is_true()
	var outside := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(70.0))
	assert_bool(HitboxComponent.is_in_arc(Vector3.ZERO, Vector3.FORWARD, outside, 120.0)).is_false()


func test_arc_ignores_height_and_full_circle() -> void:
	(
		assert_bool(
			HitboxComponent.is_in_arc(Vector3.ZERO, Vector3.FORWARD, Vector3(0, 5, -1), 90.0)
		)
		. is_true()
	)
	(
		assert_bool(
			HitboxComponent.is_in_arc(Vector3.ZERO, Vector3.FORWARD, Vector3(0, 0, 1), 360.0)
		)
		. is_true()
	)


func test_finds_targets_in_front_and_in_reach_only() -> void:
	var front := _hurtbox(Vector3(0, 0, -1))
	var front_far := _hurtbox(Vector3(0.3, 0, -1.3))
	_hurtbox(Vector3(0, 0, 1))
	_hurtbox(Vector3(0, 0, -5))
	await get_tree().physics_frame
	var targets := _hitbox.find_targets(Vector3.FORWARD, 1.4, 120.0)
	assert_array(targets).has_size(2)
	assert_object(targets[0]).is_same(front)
	assert_object(targets[1]).is_same(front_far)


func test_skips_own_hurtbox() -> void:
	var own := _hurtbox(Vector3(0, 0, -0.5))
	_hitbox.own_hurtbox = own
	await get_tree().physics_frame
	assert_array(_hitbox.find_targets(Vector3.FORWARD, 1.4, 360.0)).is_empty()


func test_ignores_hurtboxes_on_other_layers() -> void:
	var other := _hurtbox(Vector3(0, 0, -1))
	other.collision_layer = 1
	await get_tree().physics_frame
	assert_array(_hitbox.find_targets(Vector3.FORWARD, 1.4, 120.0)).is_empty()


func test_strike_damages_every_target_and_reports() -> void:
	var a := _hurtbox(Vector3(-0.5, 0, -1))
	var b := _hurtbox(Vector3(0.5, 0, -1))
	await get_tree().physics_frame
	var landed: Array = []
	_hitbox.hit_landed.connect(
		func(target: HurtboxComponent, dealt: float) -> void: landed.append([target, dealt])
	)
	var targets := _hitbox.strike(_hit(10.0), Vector3.FORWARD, 1.4, 120.0)
	assert_array(targets).has_size(2)
	assert_float(a.health.current_health).is_equal(a.health.max_health - 10.0)
	assert_float(b.health.current_health).is_equal(b.health.max_health - 10.0)
	assert_int(landed.size()).is_equal(2)


func test_a_parry_stops_the_swing_before_the_targets_behind() -> void:
	var near := _hurtbox(Vector3(0, 0, -0.8))
	var far := _hurtbox(Vector3(0, 0, -1.3))
	var facing := FacingComponent.new()
	near.add_child(facing)
	facing.face_towards(Vector3.BACK)
	var weapon := WeaponComponent.new()
	weapon.equip(preload("res://items/weapons/generic_sword.tres"))
	near.add_child(weapon)
	near.parry = ParryComponent.new()
	near.parry.weapon = weapon
	near.parry.facing = facing
	near.parry.wielder = near
	near.add_child(near.parry)
	near.parry.update(true, 0.0)
	await get_tree().physics_frame
	var landed: Array = []
	_hitbox.hit_landed.connect(
		func(target: HurtboxComponent, _dealt: float) -> void: landed.append(target)
	)
	var hit := _hit(10.0)
	hit.source = _root
	var reached := _hitbox.strike(hit, Vector3.FORWARD, 1.6, 120.0)
	assert_bool(hit.parried).is_true()
	assert_array(reached).contains_exactly([near])
	assert_array(landed).is_empty()
	assert_float(near.health.current_health).is_equal(near.health.max_health)
	assert_float(far.health.current_health).is_equal(far.health.max_health)
