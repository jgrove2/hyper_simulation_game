extends GdUnitTestSuite
## The warthog: a Creature with generic vitals, its own frames and no brain.

const WARTHOG := preload("res://entities/creatures/warthog/warthog.tscn")
const FRAMES := preload("res://assets/creatures/warthog/frames/warthog.tres")


func _spawn() -> Creature:
	var warthog := WARTHOG.instantiate() as Creature
	add_child(warthog)
	return warthog


func _hit(amount: float) -> HitData:
	var hit := HitData.new()
	hit.amount = amount
	return hit


func test_is_a_creature_with_data_applied() -> void:
	var warthog := _spawn()
	assert_object(warthog).is_instanceof(Creature)
	assert_object(warthog).is_not_instanceof(Human)
	assert_float(warthog.health.max_health).is_equal(80.0)
	assert_float(warthog.stamina.max_stamina).is_equal(60.0)
	assert_float(warthog.movement.walk_speed).is_equal(4.0)
	assert_object(warthog.controller).is_null()
	assert_object((warthog.get_node("DirectionalSprite/Body") as AnimatedSprite3D).sprite_frames).is_same(FRAMES)
	warthog.free()


func test_frames_have_every_view() -> void:
	for anim in ["idle", "walk", "attack", "death"]:
		for view in ["down", "left", "right", "up"]:
			assert_bool(FRAMES.has_animation(StringName("%s_%s" % [anim, view]))).is_true()
	assert_bool(FRAMES.get_animation_loop(&"idle_down")).is_true()
	assert_bool(FRAMES.get_animation_loop(&"death_down")).is_false()


func test_sits_still_without_a_brain() -> void:
	var warthog := _spawn()
	var start := warthog.global_position
	for i in 30:
		warthog._physics_process(1.0 / 60.0)
	# No ground in this test, so only the horizontal position matters.
	assert_float(warthog.global_position.x).is_equal_approx(start.x, 0.001)
	assert_float(warthog.global_position.z).is_equal_approx(start.z, 0.001)
	assert_str(String(warthog.sprite.state)).is_equal("idle")
	warthog.free()


func test_hurtbox_on_hurtbox_layer() -> void:
	var warthog := _spawn()
	assert_int(warthog.hurtbox.collision_layer).is_equal(HitboxComponent.HURTBOX_LAYER_MASK)
	warthog.free()


func test_hit_flashes_because_there_is_no_hurt_art() -> void:
	var warthog := _spawn()
	warthog.hurtbox.receive_hit(_hit(10.0))
	assert_float(warthog.health.current_health).is_less(80.0)
	assert_bool(warthog.sprite.is_flashing()).is_true()
	assert_bool(warthog.is_hurt()).is_true()
	warthog.sprite._process(1.0)
	assert_bool(warthog.sprite.is_flashing()).is_false()
	assert_object((warthog.get_node("DirectionalSprite/Body") as AnimatedSprite3D).modulate).is_equal(Color.WHITE)
	warthog.free()


func test_dies_and_plays_death_once() -> void:
	var warthog := _spawn()
	warthog.hurtbox.receive_hit(_hit(1000.0))
	assert_bool(warthog.health.is_dead()).is_true()
	assert_str(String(warthog.sprite.state)).is_equal("death")
	assert_bool(warthog.sprite.is_flashing()).is_false()
	warthog.sprite.refresh()
	var body := warthog.get_node("DirectionalSprite/Body") as AnimatedSprite3D
	assert_str(String(body.animation)).starts_with("death_")
	warthog.free()


func test_can_be_driven_by_any_controller() -> void:
	var warthog := _spawn()
	var brain := EntityController.new()
	brain.move_override = Vector2.RIGHT
	warthog.add_child(brain)
	warthog.controller = brain
	for i in 10:
		warthog._physics_process(1.0 / 60.0)
	assert_float(warthog.velocity.x).is_greater(1.0)
	assert_int(warthog.facing.facing).is_equal(FacingComponent.Direction.EAST)
	assert_str(String(warthog.sprite.state)).is_equal("walk")
	warthog.free()
