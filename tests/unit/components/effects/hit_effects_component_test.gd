extends GdUnitTestSuite
## HitEffectsComponent on a real void body: blood in the species' colour at
## the contact point, stains on the body and the ground, sparks on blocks
## and parries, camera shake, and the sound hook.

const VOID := preload("res://entities/void_creature/void_creature.tscn")
const WOLF := preload("res://entities/creatures/wolf/wolf.tscn")
const SHIELD := preload("res://items/shields/wooden_shield.tres")

var _ground: StaticBody3D
var _attacker: Node3D


class ShakeSpy:
	extends Node
	var shakes: Array = []

	func add_shake(amount: float, origin: Vector3) -> void:
		shakes.append([amount, origin])


func before_test() -> void:
	_ground = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(50, 1, 50)
	shape.shape = box
	shape.position.y = -0.5
	_ground.add_child(shape)
	add_child(_ground)
	_attacker = Node3D.new()
	add_child(_attacker)
	# In front of the void (it faces +Z... any side works: two metres east).
	_attacker.global_position = Vector3(2, 0, 0)


func after_test() -> void:
	_ground.free()
	_attacker.free()
	for child in get_children():
		if child is ImpactParticles or child is BloodStain or child is OmniLight3D:
			child.free()


func _spawn(scene: PackedScene = VOID) -> Creature:
	var creature := scene.instantiate() as Creature
	add_child(creature)
	var effects := _effects(creature)
	effects.ground_stain_delay = 0.0
	return creature


func _effects(creature: Creature) -> HitEffectsComponent:
	return creature.get_node(^"HitEffectsComponent") as HitEffectsComponent


func _hit(amount: float = 10.0, heavy: bool = false) -> HitData:
	var hit := HitData.new()
	hit.amount = amount
	hit.is_heavy = heavy
	hit.source = _attacker
	return hit


func _spawned(type: Variant) -> Array:
	var found := []
	for child in get_children():
		if is_instance_of(child, type):
			found.append(child)
	return found


func test_contact_is_on_the_side_facing_the_attacker_at_chest_height() -> void:
	var creature := _spawn()
	var effects := _effects(creature)
	var contact := effects.get_contact_point(_hit())
	assert_float(contact.x).is_between(0.15, 0.6)
	assert_float(contact.z).is_equal_approx(0.0, 0.01)
	assert_float(contact.y).is_between(0.9, 1.5)
	assert_vector(effects.get_hit_direction(_hit())).is_equal_approx(
		Vector3.LEFT, Vector3.ONE * 0.001
	)
	creature.free()


func test_flesh_hit_bursts_blood_in_the_species_colour() -> void:
	var creature := _spawn()
	var played: Array = []
	_effects(creature).effect_played.connect(
		func(kind: int, at: Vector3, strength: float) -> void: played.append([kind, at, strength])
	)
	creature.hurtbox.receive_hit(_hit())
	assert_int(played.size()).is_equal(1)
	assert_int(played[0][0]).is_equal(HitEffectsComponent.Kind.FLESH)
	var bursts := _spawned(ImpactParticles)
	assert_int(bursts.size()).is_equal(1)
	var burst: ImpactParticles = bursts[0]
	assert_str(String(burst.name)).is_equal("BloodBurst")
	assert_vector(burst.global_position).is_equal_approx(played[0][1], Vector3.ONE * 0.001)
	# Thrown away from the attacker (who stands east): westwards and up.
	assert_float(burst.direction.x).is_less(0.0)
	assert_float(burst.direction.y).is_greater(0.0)
	# Dark purple, from the void's data.
	var first: Color = burst.color_ramp.colors[0]
	assert_float(first.b).is_greater(first.g)
	assert_float(first.r).is_greater(first.g)
	creature.free()


func test_blood_colour_is_per_species() -> void:
	assert_object(VoidData.new().blood_color).is_equal(VoidData.VOID_BLOOD)
	var plain := CreatureData.new()
	assert_float(plain.blood_color.r).is_greater(plain.blood_color.b * 4.0)
	var creature := _spawn()
	creature.data = creature.data.duplicate()
	creature.data.blood_color = Color.GREEN
	creature.hurtbox.receive_hit(_hit())
	var stain: BloodStain = _effects(creature).get_body_stains()[0]
	assert_object(stain.modulate).is_equal(Color.GREEN)
	creature.free()


func test_stains_the_body_on_a_bone_and_the_ground_below() -> void:
	var creature := _spawn()
	var effects := _effects(creature)
	var ground_before := BloodStain.get_ground_count()
	creature.hurtbox.receive_hit(_hit())
	var stains := effects.get_body_stains()
	assert_int(stains.size()).is_equal(1)
	assert_object(stains[0].get_parent()).is_instanceof(BoneAttachment3D)
	# Near the contact and projecting into the body (its +Y faces the attacker).
	var contact := effects.last_contact
	assert_float(stains[0].global_position.distance_to(contact)).is_less(0.05)
	assert_float(stains[0].global_basis.y.normalized().x).is_greater(0.9)
	assert_int(BloodStain.get_ground_count()).is_greater(ground_before)
	var ground: Array = _spawned(BloodStain)
	assert_int(ground.size()).is_greater_equal(1)
	assert_float((ground[0] as BloodStain).global_position.y).is_equal_approx(0.05, 0.01)
	creature.free()


func test_body_stains_are_capped() -> void:
	var creature := _spawn()
	var effects := _effects(creature)
	effects.max_body_stains = 3
	effects.ground_stains_enabled = false
	for i in 6:
		creature.health.reset()
		creature.hurtbox.receive_hit(_hit(2.0))
	assert_int(effects.get_body_stains().size()).is_equal(3)
	creature.free()


func test_ground_stains_are_capped_worldwide() -> void:
	for i in BloodStain.MAX_GROUND_STAINS + 5:
		var stain := BloodStain.create(Color.RED, 0.5, 0.5)
		add_child(stain)
		BloodStain.track_ground(stain)
	await get_tree().process_frame
	assert_int(BloodStain.get_ground_count()).is_equal(BloodStain.MAX_GROUND_STAINS)


func test_stains_fade_and_go() -> void:
	var stain := BloodStain.create(Color(1, 0, 0, 1), 0.5, 0.5)
	stain.lifetime = 2.0
	stain.fade_time = 1.0
	add_child(stain)
	stain._process(1.5)
	assert_float(stain.modulate.a).is_equal_approx(0.5, 0.01)
	stain._process(1.0)
	assert_bool(stain.is_queued_for_deletion()).is_true()
	await get_tree().process_frame


func test_parts_can_be_switched_off() -> void:
	var creature := _spawn()
	var effects := _effects(creature)
	effects.blood_enabled = false
	creature.hurtbox.receive_hit(_hit())
	assert_array(_spawned(ImpactParticles)).is_empty()
	assert_array(effects.get_body_stains()).is_empty()
	creature.free()


func test_species_without_blood_does_not_bleed() -> void:
	var creature := _spawn()
	creature.data = creature.data.duplicate()
	creature.data.bleeds = false
	creature.hurtbox.receive_hit(_hit())
	assert_array(_spawned(ImpactParticles)).is_empty()
	creature.free()


func test_shield_block_throws_sparks_and_no_blood() -> void:
	var creature := _spawn() as VoidCreature
	creature.off_hand.equip(SHIELD)
	creature.off_hand.set_blocking(true)
	creature.facing.face_towards(Vector3.RIGHT)
	var played: Array = []
	_effects(creature).effect_played.connect(
		func(kind: int, _at: Vector3, _s: float) -> void: played.append(kind)
	)
	var hit := _hit()
	creature.hurtbox.receive_hit(hit)
	assert_bool(hit.blocked).is_true()
	assert_array(played).is_equal([HitEffectsComponent.Kind.BLOCK])
	var bursts := _spawned(ImpactParticles)
	assert_int(bursts.size()).is_equal(1)
	assert_str(String((bursts[0] as ImpactParticles).name)).is_equal("Sparks")
	# Sparks fly back at the attacker.
	assert_float((bursts[0] as ImpactParticles).direction.x).is_greater(0.0)
	assert_array(_effects(creature).get_body_stains()).is_empty()
	assert_vector(bursts[0].global_position * Vector3(1, 0, 1)).is_equal_approx(
		Vector3.ZERO, Vector3.ONE * 0.05
	)
	assert_int(_spawned(OmniLight3D).size()).is_equal(1)
	creature.free()


func test_parry_throws_sparks_brighter_when_perfect() -> void:
	var creature := _spawn()
	var effects := _effects(creature)
	var played: Array = []
	effects.effect_played.connect(
		func(kind: int, _at: Vector3, _s: float) -> void: played.append(kind)
	)
	var hit := _hit()
	hit.parried = true
	effects._on_hit_parried(hit)
	var normal := (_spawned(ImpactParticles)[0] as ImpactParticles).amount
	hit.perfect_parry = true
	effects._on_hit_parried(hit)
	assert_array(played).is_equal(
		[HitEffectsComponent.Kind.PARRY, HitEffectsComponent.Kind.PERFECT_PARRY]
	)
	var amounts := _spawned(ImpactParticles).map(func(p: ImpactParticles) -> int: return p.amount)
	assert_int(amounts.max()).is_greater(normal)
	# Sparks start on the middle of the creature.
	assert_float(effects.last_contact.x).is_equal_approx(0.0, 0.05)
	assert_float(effects.last_contact.z).is_equal_approx(0.0, 0.05)
	assert_array(effects.get_body_stains()).is_empty()
	creature.free()


func test_hits_shake_the_camera_by_strength() -> void:
	var spy := ShakeSpy.new()
	spy.add_to_group(HitEffectsComponent.SHAKE_GROUP)
	add_child(spy)
	var creature := _spawn()
	creature.hurtbox.receive_hit(_hit(4.0))
	creature.health.reset()
	creature.hurtbox.receive_hit(_hit(30.0, true))
	assert_int(spy.shakes.size()).is_equal(2)
	assert_float(spy.shakes[1][0]).is_greater(spy.shakes[0][0])
	_effects(creature).camera_shake_enabled = false
	creature.hurtbox.receive_hit(_hit())
	assert_int(spy.shakes.size()).is_equal(2)
	creature.free()
	spy.free()


func test_sound_slot_plays_at_the_contact() -> void:
	var creature := _spawn()
	_effects(creature).flesh_sound = AudioStreamGenerator.new()
	creature.hurtbox.receive_hit(_hit())
	var players := _spawned(AudioStreamPlayer3D)
	assert_int(players.size()).is_equal(1)
	assert_vector((players[0] as Node3D).global_position).is_equal_approx(
		_effects(creature).last_contact, Vector3.ONE * 0.001
	)
	(players[0] as Node).free()
	creature.free()


func test_wolf_bleeds_red_without_a_rig() -> void:
	var wolf := _spawn(WOLF)
	wolf.hurtbox.receive_hit(_hit())
	var bursts := _spawned(ImpactParticles)
	assert_int(bursts.size()).is_equal(1)
	var first: Color = (bursts[0] as ImpactParticles).color_ramp.colors[0]
	assert_float(first.r).is_greater(first.b * 2.0)
	wolf.free()


func test_particles_free_themselves() -> void:
	var burst := ImpactParticles.sparks(Vector3.RIGHT, 0.5)
	add_child(burst)
	assert_bool(burst.emitting).is_true()
	assert_bool(burst.one_shot).is_true()
	burst.free()


func test_a_tracked_blow_bleeds_where_the_blade_touched() -> void:
	var creature := _spawn()
	await get_tree().physics_frame
	var effects := _effects(creature)
	var hit := _hit()
	hit.has_contact = true
	hit.contact_point = creature.global_position + Vector3(0.2, 0.7, 0.15)
	hit.contact_motion = Vector3(0, 0, -1)
	assert_vector(effects.get_contact_point(hit)).is_equal(hit.contact_point)
	creature.hurtbox.receive_hit(hit)
	assert_vector(effects.last_contact).is_equal(hit.contact_point)
	assert_int(effects.last_kind).is_equal(HitEffectsComponent.Kind.FLESH)
	# Thrown between away-from-the-attacker (-X) and along the blade (-Z).
	var spray := effects.get_spray_direction(hit)
	assert_float(spray.x).is_less(-0.3)
	assert_float(spray.z).is_less(-0.3)


func test_a_tracked_block_sparks_on_the_shield_where_struck() -> void:
	var creature := _spawn() as VoidCreature
	creature.off_hand.equip(SHIELD)
	creature.weapon_visual.draw(false)
	creature.off_hand.set_blocking(true)
	await get_tree().physics_frame
	var effects := _effects(creature)
	var hit := _hit()
	hit.has_contact = true
	hit.struck_shield = true
	hit.contact_point = creature.global_position + Vector3(0.45, 1.1, 0.1)
	creature.hurtbox.receive_hit(hit)
	assert_bool(hit.blocked).is_true()
	assert_int(effects.last_kind).is_equal(HitEffectsComponent.Kind.BLOCK)
	assert_vector(effects.last_contact).is_equal(hit.contact_point)


func test_sparks_start_at_the_contact_not_the_world_origin() -> void:
	# A burst emits as it enters the tree: it must already stand at the
	# contact then, not move there after.
	var creature := _spawn() as VoidCreature
	creature.global_position = Vector3(3, 0, 3)
	creature.off_hand.equip(SHIELD)
	creature.weapon_visual.draw(false)
	creature.off_hand.set_blocking(true)
	await get_tree().physics_frame
	var entered_at: Array[Vector3] = []
	child_entered_tree.connect(
		func(node: Node) -> void:
			if node is ImpactParticles:
				entered_at.append((node as Node3D).position)
	)
	var hit := _hit()
	hit.has_contact = true
	hit.struck_shield = true
	hit.contact_point = Vector3(3.4, 1.1, 3.1)
	creature.hurtbox.receive_hit(hit)
	assert_int(entered_at.size()).is_equal(1)
	assert_vector(entered_at[0]).is_equal_approx(hit.contact_point, Vector3.ONE * 0.001)
	creature.free()
