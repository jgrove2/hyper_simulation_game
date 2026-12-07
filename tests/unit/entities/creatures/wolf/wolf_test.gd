extends GdUnitTestSuite
## The wolf: a Creature with a rigged PixelModel and a territorial controller.

const WOLF := preload("res://entities/creatures/wolf/wolf.tscn")


func _spawn() -> Creature:
	var wolf := WOLF.instantiate() as Creature
	add_child(wolf)
	return wolf


func test_is_a_creature_with_data_applied() -> void:
	var wolf := _spawn()
	assert_object(wolf).is_instanceof(Creature)
	assert_object(wolf).is_not_instanceof(VoidCreature)
	assert_float(wolf.health.max_health).is_equal(90.0)
	assert_float(wolf.movement.walk_speed).is_equal(5.0)
	assert_object(wolf.controller).is_instanceof(WolfController)
	assert_bool(wolf.is_in_group(&"animal")).is_true()
	wolf.free()


func test_drawn_as_128_px_pixel_model() -> void:
	var wolf := _spawn()
	var model := wolf.visual as PixelModel
	assert_object(model).is_not_null()
	assert_object(model.get_model()).is_not_null()
	assert_vector(Vector2(model.get_capture_viewport().size)).is_equal(Vector2(128, 128))
	wolf.free()


func test_rigged_model_plays_idle_and_has_walk_and_hurt_clips() -> void:
	var wolf := _spawn()
	var model := wolf.visual as PixelModel
	await get_tree().physics_frame
	await get_tree().process_frame
	var player := model.get_model().find_child("AnimationPlayer", true, false) as AnimationPlayer
	assert_object(model.get_simulation_skeleton()).is_instanceof(Skeleton3D)
	assert_str(String(player.current_animation)).is_equal("idle")
	assert_int(player.get_animation(&"idle").loop_mode).is_equal(Animation.LOOP_LINEAR)
	assert_bool(model.has_state(&"walk")).is_true()
	assert_int(player.get_animation(&"walk").loop_mode).is_equal(Animation.LOOP_LINEAR)
	assert_bool(model.has_state(&"hurt")).is_true()
	wolf.free()


func test_hit_bleeds_red_and_death_falls() -> void:
	var wolf := _spawn()
	var effects := wolf.get_node(^"HitEffectsComponent") as HitEffectsComponent
	effects.ground_stain_delay = 0.0
	var played: Array = []
	effects.effect_played.connect(func(kind: int, _at: Vector3, _s: float) -> void: played.append(kind))
	var hit := HitData.new()
	hit.amount = 5.0
	wolf.hurtbox.receive_hit(hit)
	assert_array(played).is_equal([HitEffectsComponent.Kind.FLESH])
	var burst := wolf.get_parent().find_child("BloodBurst", false, false) as ImpactParticles
	assert_object(burst).is_not_null()
	assert_float(wolf.data.blood_color.r).is_greater(wolf.data.blood_color.b)
	wolf.health.take_damage(10000.0)
	assert_str(String(wolf.visual.state)).is_equal("death")
	wolf.free()


func test_death_ragdolls_for_good() -> void:
	var wolf := _spawn()
	wolf.health.take_damage(10000.0)
	assert_bool(wolf.ragdoll.is_active()).is_true()
	assert_int(wolf.ragdoll.mode).is_equal(RagdollComponent.Mode.BONES)
	await get_tree().process_frame
	assert_bool(wolf.collision.disabled).is_true()
	assert_bool(wolf.hurtbox_shape.disabled).is_true()
	var hit := HitData.new()
	hit.amount = 5.0
	assert_float(wolf.hurtbox.receive_hit(hit)).is_equal(0.0)
	wolf.free()


func test_editor_preview_is_gone_in_game() -> void:
	var wolf := _spawn()
	await await_idle_frame()
	assert_object(wolf.get_node_or_null("EditorPreview")).is_null()
	wolf.free()
