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


func test_flinch_falls_back_to_the_plain_clip_without_a_directional_one() -> void:
	var creature := _victim()
	creature.hurtbox.receive_hit(_hit_from(Vector3(0, 0, 1), true))
	assert_str(String(creature.receiver.last_clip)).is_equal("hit_heavy")
	assert_str(String(creature.visual.get_action_clip())).is_equal("hit_heavy")


func test_flinch_picks_the_directional_clip_when_the_library_has_it() -> void:
	var creature := _victim()
	# The shared library has the Paragon flinches; take the front one out
	# to see the fallback.
	var library := (creature.visual.actions as AnimationLibrary).duplicate() as AnimationLibrary
	library.remove_animation(&"hit_front_light")
	creature.visual.actions = library
	var directions: Array = []
	creature.receiver.flinched.connect(
		func(d: CombatReceiver.Direction, _h: bool, _c: StringName) -> void: directions.append(d)
	)
	creature.hurtbox.receive_hit(_hit_from(Vector3(0, 0, 1.5)))
	assert_str(String(creature.receiver.last_clip)).is_equal("hit_back_light")
	assert_array(directions).is_equal([CombatReceiver.Direction.BACK])
	# From the front it has none: the plain one.
	creature.hurtbox.receive_hit(_hit_from(Vector3(0, 0, -1.5)))
	assert_str(String(creature.receiver.last_clip)).is_equal("hit_light")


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
