extends GdUnitTestSuite
## CombatReceiver: the victim's freeze and its directional flinch.

const VOID := preload("res://entities/void_creature/void_creature.tscn")


func test_direction_of_a_blow() -> void:
	var at := Vector3.ZERO
	var forward := Vector3.FORWARD  # -Z
	assert_int(CombatReceiver.direction_of(at, forward, Vector3(0, 0, -2))).is_equal(
		CombatReceiver.Direction.FRONT
	)
	assert_int(CombatReceiver.direction_of(at, forward, Vector3(0, 0, 2))).is_equal(
		CombatReceiver.Direction.BACK
	)
	assert_int(CombatReceiver.direction_of(at, forward, Vector3(-2, 0, 0))).is_equal(
		CombatReceiver.Direction.LEFT
	)
	assert_int(CombatReceiver.direction_of(at, forward, Vector3(2, 0, 0.5))).is_equal(
		CombatReceiver.Direction.RIGHT
	)
	# No source position to speak of: the front.
	assert_int(CombatReceiver.direction_of(at, forward, at)).is_equal(CombatReceiver.Direction.FRONT)


func _victim() -> VoidCreature:
	var creature: VoidCreature = auto_free(VOID.instantiate())
	add_child(creature)
	creature.set_physics_process(false)
	creature.facing.face_towards(Vector3.FORWARD)
	return creature


func _hit_from(position: Vector3, heavy: bool = false) -> HitData:
	var source: Node3D = auto_free(Node3D.new())
	add_child(source)
	source.global_position = position
	var hit := HitData.new()
	hit.amount = 1.0
	hit.is_heavy = heavy
	hit.source = source
	hit.hit_stop_duration = 0.08
	hit.hit_stop_scale = 0.03
	return hit


func test_a_hit_freezes_the_victim_for_the_hits_length() -> void:
	var creature := _victim()
	creature.hurtbox.receive_hit(_hit_from(Vector3(0, 0, -1)))
	assert_bool(creature.hit_stop.is_active()).is_true()
	assert_float(creature.hit_stop.time_left).is_equal_approx(0.08, 0.0001)
	assert_float(creature.get_time_scale()).is_equal(0.03)


func test_flinch_from_the_front_is_the_plain_clip() -> void:
	var creature := _victim()
	creature.hurtbox.receive_hit(_hit_from(Vector3(0, 0, -1), true))
	assert_str(String(creature.receiver.last_clip)).is_equal("hit_heavy")
	assert_str(String(creature.visual.get_action_clip())).is_equal("hit_heavy")


func test_every_side_has_its_own_flinch_in_the_shared_library() -> void:
	var creature := _victim()
	var directions: Array = []
	creature.receiver.flinched.connect(
		func(d: CombatReceiver.Direction, _h: bool, _c: StringName) -> void: directions.append(d)
	)
	var clips: Array[String] = []
	for heavy: bool in [false, true]:
		for side: Vector3 in [Vector3(0, 0, 1.5), Vector3(-1.5, 0, 0), Vector3(1.5, 0, 0)]:
			creature.hurtbox.receive_hit(_hit_from(side, heavy))
			clips.append(String(creature.receiver.last_clip))
	assert_array(clips).is_equal(
		[
			"hit_back_light", "hit_left_light", "hit_right_light",
			"hit_back_heavy", "hit_left_heavy", "hit_right_heavy",
		]
	)
	assert_array(directions.slice(0, 3)).is_equal(
		[CombatReceiver.Direction.BACK, CombatReceiver.Direction.LEFT, CombatReceiver.Direction.RIGHT]
	)


func test_a_high_or_low_blow_takes_its_own_clip_when_the_library_has_it() -> void:
	var creature := _victim()
	var library := (creature.visual.actions as AnimationLibrary).duplicate() as AnimationLibrary
	library.add_animation(&"hit_left_high_light", library.get_animation(&"hit_light"))
	creature.visual.actions = library
	var hit := _hit_from(Vector3(-1.5, 0, 0))
	hit.height = HitData.Height.HIGH
	creature.hurtbox.receive_hit(hit)
	assert_str(String(creature.receiver.last_clip)).is_equal("hit_left_high_light")
	# Low from the left has none: the side's own clip.
	hit = _hit_from(Vector3(-1.5, 0, 0))
	hit.height = HitData.Height.LOW
	creature.hurtbox.receive_hit(hit)
	assert_str(String(creature.receiver.last_clip)).is_equal("hit_left_light")


func test_knock_back_pushes_along_the_blow() -> void:
	var creature := _victim()
	# From behind and to the right: thrown forward and to the left.
	var hit := _hit_from(Vector3(1, 0, 1))
	hit.knockback = 2.0
	creature.hurtbox.receive_hit(hit)
	var push := creature.movement.knockback_velocity
	assert_float(push.length()).is_equal_approx(2.0 * creature.receiver.knockback_speed, 0.001)
	assert_vector(push.normalized()).is_equal_approx(
		Vector3(-1, 0, -1).normalized(), Vector3.ONE * 0.001
	)


func test_no_knock_back_without_a_push_in_the_hit() -> void:
	var creature := _victim()
	creature.hurtbox.receive_hit(_hit_from(Vector3(0, 0, -1)))
	assert_vector(creature.movement.knockback_velocity).is_equal(Vector3.ZERO)


## Spine bend of the drawn copy after [param frames] steps of the model.
func _bend_after(creature: VoidCreature, frames: int) -> Vector2:
	for i in frames:
		creature.visual._process(1.0 / 60.0)
	return creature.visual.get_recoil_modifiers()[0].get_spine_bend()


func test_recoil_bends_the_body_along_the_blow() -> void:
	# Bend is (pitch, roll): + pitch tips the top forward, + roll to the
	# body's right. The victim faces -Z.
	var cases := {
		Vector3(0, 0, -1.5): Vector2(-1, 0),  # front: rocks back
		Vector3(0, 0, 1.5): Vector2(1, 0),  # back: thrown forward
		Vector3(-1.5, 0, 0): Vector2(0, 1),  # left: tips to its right
		Vector3(1.5, 0, 0): Vector2(0, -1),  # right: tips to its left
	}
	for at: Vector3 in cases:
		var creature := _victim()
		creature.visual.set_process(false)
		creature.hit_stop = null
		creature.receiver.hit_stop = null
		# Let the drawn model finish turning to the facing first.
		_bend_after(creature, 90)
		creature.hurtbox.receive_hit(_hit_from(at))
		var bend := _bend_after(creature, 6)
		assert_float(bend.length()).is_greater(deg_to_rad(3.0))
		assert_vector(Vector3(bend.normalized().x, bend.normalized().y, 0)).is_equal_approx(
			Vector3(cases[at].x, cases[at].y, 0), Vector3.ONE * 0.05
		)
		# It springs back.
		assert_float(_bend_after(creature, 120).length()).is_less(deg_to_rad(0.3))


func test_recoil_shows_over_a_blocked_hit_but_smaller() -> void:
	var creature := _victim()
	creature.visual.set_process(false)
	var hit := _hit_from(Vector3(0, 0, -1))
	hit.blocked = true
	creature.receiver.hit_stop = null
	creature.hurtbox.hit_received.emit(hit, 0.0)
	var blocked := _bend_after(creature, 6).length()
	var other := _victim()
	other.visual.set_process(false)
	other.receiver.hit_stop = null
	other.hurtbox.hit_received.emit(_hit_from(Vector3(0, 0, -1)), 1.0)
	assert_float(blocked).is_greater(0.0)
	assert_float(blocked).is_less(_bend_after(other, 6).length())


func test_blocked_hit_freezes_but_does_not_flinch() -> void:
	var creature := _victim()
	var hit := _hit_from(Vector3(0, 0, -1))
	creature.hurtbox.hit_received.emit(hit, 0.0)
	hit.blocked = true
	creature.receiver.last_clip = &""
	creature.hit_stop.clear()
	creature.hurtbox.hit_received.emit(hit, 0.0)
	assert_bool(creature.hit_stop.is_active()).is_true()
	assert_str(String(creature.receiver.last_clip)).is_equal("")


func test_a_tracked_blow_flinches_from_where_the_weapon_landed() -> void:
	var creature := _victim()
	# The attacker stands in front, but the blade lands on the body's left.
	var hit := _hit_from(Vector3(0, 0, -1))
	hit.has_contact = true
	hit.contact_point = creature.global_position + Vector3(-0.25, 1.0, -0.05)
	assert_int(creature.receiver.get_direction(hit)).is_equal(CombatReceiver.Direction.LEFT)
	# The recoil goes from the contact into the body; the push keeps the
	# attacker's line.
	assert_vector(creature.receiver.get_recoil_direction(hit)).is_equal_approx(
		Vector3(1, 0, 0.2).normalized(), Vector3.ONE * 0.01
	)
	assert_vector(creature.receiver.get_push_direction(hit)).is_equal_approx(
		Vector3.BACK, Vector3.ONE * 0.01
	)
