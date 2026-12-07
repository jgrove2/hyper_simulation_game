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


# --- Tracked swings ----------------------------------------------------------------

## The blade's [from, to] each physics frame comes from this (world space).
var _blade: Array[PackedVector3Array] = []


func _track() -> void:
	_hitbox.segment_source = func() -> Array[PackedVector3Array]: return _blade
	_hitbox.pivot_height = 1.0
	_hitbox.set_physics_process(false)


## A blade held out from the shoulder (y 1) along [param direction].
func _held(direction: Vector3, from: float = 0.4, to: float = 1.4) -> PackedVector3Array:
	var shoulder := Vector3(0, 1, 0)
	var along := direction.normalized()
	return PackedVector3Array([shoulder + along * from, shoulder + along * to])


func _sweep_to(segment: PackedVector3Array) -> void:
	_blade = [segment]
	_hitbox._physics_process(1.0 / 60.0)


func test_arc_lerp_keeps_the_radius_round_the_pivot() -> void:
	var middle := HitboxComponent.arc_lerp(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3.ZERO, 0.5)
	assert_float(middle.length()).is_equal_approx(1.0, 0.001)
	assert_vector(middle).is_equal_approx(Vector3(0.7071, 0, -0.7071), Vector3.ONE * 0.001)


func test_nothing_to_track_means_no_swing() -> void:
	_track()
	assert_bool(_hitbox.begin_swing(_hit(10.0))).is_false()
	_blade = [_held(Vector3.RIGHT)]
	assert_bool(_hitbox.can_track()).is_true()
	_hitbox.track_weapon = false
	assert_bool(_hitbox.can_track()).is_false()


func test_a_blade_that_crosses_a_body_between_two_frames_still_hits_it() -> void:
	var target := _hurtbox(Vector3(0, 0.65, -1))
	_track()
	await get_tree().physics_frame
	# One frame on the right, the next on the left: the blade never overlaps
	# the body on either frame.
	_blade = [_held(Vector3(1, 0, -0.3))]
	var hit := _hit(10.0)
	assert_bool(_hitbox.begin_swing(hit)).is_true()
	assert_float(target.health.current_health).is_equal(target.health.max_health)
	_sweep_to(_held(Vector3(-1, 0, -0.3)))
	assert_float(target.health.current_health).is_equal(target.health.max_health - 10.0)
	assert_bool(hit.has_contact).is_true()
	# On the body's surface, facing the swing.
	var flat := Vector2(hit.contact_point.x, hit.contact_point.z + 1.0)
	assert_float(flat.length()).is_less_equal(0.26)
	assert_float(hit.contact_point.y).is_equal_approx(1.0, 0.05)
	assert_float(hit.contact_motion.x).is_less(0.0)


func test_one_hit_per_body_per_swing() -> void:
	var target := _hurtbox(Vector3(0, 0.65, -1))
	_track()
	await get_tree().physics_frame
	_blade = [_held(Vector3(1, 0, -0.3))]
	_hitbox.begin_swing(_hit(10.0))
	_sweep_to(_held(Vector3(-1, 0, -0.3)))
	_sweep_to(_held(Vector3(1, 0, -0.3)))
	_sweep_to(_held(Vector3(-1, 0, -0.3)))
	assert_float(target.health.current_health).is_equal(target.health.max_health - 10.0)
	assert_array(_hitbox.struck).contains_exactly([target])
	# A new swing may hit it again.
	_hitbox.begin_swing(_hit(10.0))
	_sweep_to(_held(Vector3(1, 0, -0.3)))
	assert_float(target.health.current_health).is_equal(target.health.max_health - 20.0)


func test_a_blade_that_falls_short_misses() -> void:
	var target := _hurtbox(Vector3(0, 0.65, -2))
	_track()
	await get_tree().physics_frame
	_blade = [_held(Vector3(1, 0, -0.3))]
	_hitbox.begin_swing(_hit(10.0))
	_sweep_to(_held(Vector3(-1, 0, -0.3)))
	assert_float(target.health.current_health).is_equal(target.health.max_health)


func test_a_wide_arc_in_one_frame_is_swept_round_not_across() -> void:
	# The tip goes from the right to the left in one frame, round the front
	# where the body stands: a straight line between the two would cut
	# across just in front of the wielder and fall short of it.
	var target := _hurtbox(Vector3(0, 0.65, -1.1))
	_track()
	await get_tree().physics_frame
	_blade = [_held(Vector3(1, 0, -0.2))]
	_hitbox.begin_swing(_hit(10.0))
	_sweep_to(_held(Vector3(-1, 0, -0.2)))
	assert_float(target.health.current_health).is_equal(target.health.max_health - 10.0)


func test_skips_its_own_body() -> void:
	var own := _hurtbox(Vector3(0, 0.65, -1))
	_hitbox.own_hurtbox = own
	_track()
	await get_tree().physics_frame
	_blade = [_held(Vector3(1, 0, -0.3))]
	_hitbox.begin_swing(_hit(10.0))
	_sweep_to(_held(Vector3(-1, 0, -0.3)))
	assert_float(own.health.current_health).is_equal(own.health.max_health)


func _shield_for(target: HurtboxComponent, at: Vector3) -> ShieldGuard:
	var off_hand := OffHandComponent.new()
	target.add_child(off_hand)
	target.off_hand = off_hand
	var guard := ShieldGuard.create(Vector3(0.6, 0.8, 0.08), Vector3.ZERO, target, off_hand)
	_root.add_child(guard)
	guard.global_position = at
	off_hand.shield = preload("res://items/shields/wooden_shield.tres")
	off_hand.set_blocking(true)
	return guard


func test_a_raised_shield_in_the_way_takes_the_blow() -> void:
	var target := _hurtbox(Vector3(0, 0.65, -1))
	var guard := _shield_for(target, Vector3(0, 1.0, -0.6))
	assert_bool(guard.is_raised()).is_true()
	_track()
	await get_tree().physics_frame
	var hit := _hit(10.0)
	var contacts: Array = []
	_hitbox.contact_made.connect(
		func(t: HurtboxComponent, h: HitData, _d: float) -> void: contacts.append([t, h.struck_shield])
	)
	_blade = [_held(Vector3(1, 0, -0.3))]
	_hitbox.begin_swing(hit)
	_sweep_to(_held(Vector3(-1, 0, -0.3)))
	assert_array(contacts).has_size(1)
	assert_object(contacts[0][0]).is_same(target)
	assert_bool(contacts[0][1]).is_true()
	assert_bool(hit.blocked).is_true()
	# The shield's face, in front of the body.
	assert_float(hit.contact_point.z).is_greater(-0.7)


func test_a_lowered_shield_catches_nothing() -> void:
	var target := _hurtbox(Vector3(0, 0.65, -1))
	var guard := _shield_for(target, Vector3(0, 1.0, -0.6))
	guard.off_hand.set_blocking(false)
	assert_bool(guard.is_raised()).is_false()
	_track()
	await get_tree().physics_frame
	var hit := _hit(10.0)
	_blade = [_held(Vector3(1, 0, -0.3))]
	_hitbox.begin_swing(hit)
	_sweep_to(_held(Vector3(-1, 0, -0.3)))
	assert_bool(hit.struck_shield).is_false()
	assert_float(target.health.current_health).is_equal(target.health.max_health - 10.0)


func test_a_blade_that_comes_round_the_shield_hits_the_body() -> void:
	var target := _hurtbox(Vector3(0, 0.65, -1))
	# Raised, but held off to the far side.
	_shield_for(target, Vector3(-1.2, 1.0, -1.0))
	_track()
	await get_tree().physics_frame
	var hit := _hit(10.0)
	_blade = [_held(Vector3(1, 0, -0.3))]
	_hitbox.begin_swing(hit)
	_sweep_to(_held(Vector3(-0.2, 0, -1)))
	assert_bool(hit.struck_shield).is_false()
	assert_bool(hit.blocked).is_false()
	assert_float(target.health.current_health).is_equal(target.health.max_health - 10.0)


func test_a_parry_ends_the_swing() -> void:
	var near := _hurtbox(Vector3(0.3, 0.65, -0.9))
	var far := _hurtbox(Vector3(-0.6, 0.65, -0.9))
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
	_track()
	await get_tree().physics_frame
	var hit := _hit(10.0)
	hit.source = _root
	_blade = [_held(Vector3(1, 0, -0.3))]
	_hitbox.begin_swing(hit)
	_sweep_to(_held(Vector3(-1, 0, -0.3)))
	assert_bool(hit.parried).is_true()
	assert_bool(_hitbox.is_swinging()).is_false()
	assert_float(far.health.current_health).is_equal(far.health.max_health)


func test_contact_height_sets_the_hit_height() -> void:
	var target := _hurtbox(Vector3(0, 0.65, -1))
	_track()
	_hitbox.pivot_height = 1.25
	await get_tree().physics_frame
	var hit := _hit(10.0)
	# Across the head of a 1.3 m capsule standing from 0 to 1.3.
	var head := Vector3(0, 1.25, 0)
	_blade = [PackedVector3Array([head + Vector3(1, 0, -0.5), head + Vector3(1.6, 0, -0.9)])]
	_hitbox.begin_swing(hit)
	_sweep_to(PackedVector3Array([head + Vector3(-1, 0, -0.5), head + Vector3(-1.6, 0, -0.9)]))
	assert_int(hit.height).is_equal(HitData.Height.HIGH)
