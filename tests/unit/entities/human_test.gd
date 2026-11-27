extends GdUnitTestSuite
## The Human entity on its own, as an NPC would use it.

const HUMAN := preload("res://entities/human/human.tscn")
const PLAYER := preload("res://entities/player/player.tscn")

var _ground: StaticBody3D


func before_test() -> void:
	_ground = StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(50, 1, 50)
	shape.shape = box
	shape.position.y = -0.5
	_ground.add_child(shape)
	add_child(_ground)


func after_test() -> void:
	_ground.free()


func _spawn(scene: PackedScene, data: HumanData = null) -> Human:
	var human := scene.instantiate() as Human
	if data != null:
		human.data = data
	add_child(human)
	return human


func _step(human: Human, frames: int) -> void:
	for i in frames:
		human._physics_process(1.0 / 60.0)


func test_without_controller_stands_still() -> void:
	var human := _spawn(HUMAN)
	_step(human, 30)
	assert_vector(human.global_position).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.01)
	assert_str(String(human.sprite.state)).is_equal("idle")
	human.free()


func test_any_controller_drives_it() -> void:
	var human := _spawn(HUMAN)
	var brain := EntityController.new()
	brain.move_override = Vector2.RIGHT
	human.add_child(brain)
	human.controller = brain
	_step(human, 30)
	# Velocity, not position: move_and_slide() integrates with the engine's
	# physics delta, not the one passed here, so position depends on timing.
	assert_float(human.velocity.x).is_equal_approx(human.movement.walk_speed, 0.01)
	assert_float(human.global_position.x).is_greater(0.0)
	assert_int(human.facing.facing).is_equal(FacingComponent.Direction.EAST)
	assert_str(String(human.sprite.state)).is_equal("walk")
	human.free()


func test_data_is_applied_to_components() -> void:
	var data := HumanData.new()
	data.walk_speed = 2.0
	data.acceleration_time = 0.2
	data.max_health = 60.0
	data.max_stamina = 80.0
	data.stamina_regen_per_second = 5.0
	var human := _spawn(HUMAN, data)
	assert_float(human.movement.walk_speed).is_equal(2.0)
	assert_float(human.movement.acceleration_time).is_equal(0.2)
	assert_float(human.health.current_health).is_equal(60.0)
	assert_float(human.stamina.current_stamina).is_equal(80.0)
	assert_float(human.stamina.regen_per_second).is_equal(5.0)
	human.free()


func test_shadow_mode_comes_from_data() -> void:
	var data := HumanData.new()
	data.shadow_mode = DirectionalSprite.ShadowMode.BLOB
	var human := _spawn(HUMAN, data)
	assert_int(human.sprite.shadow_mode).is_equal(DirectionalSprite.ShadowMode.BLOB)
	assert_bool(human.get_node("DirectionalSprite/Shadow").visible).is_true()
	human.free()
	var cast := _spawn(HUMAN)
	assert_bool(cast.get_node("DirectionalSprite/Shadow").visible).is_false()
	cast.free()


func test_sprite_size_comes_from_data() -> void:
	var data := HumanData.new()
	data.sprite_pixel_size = 0.05
	var human := _spawn(HUMAN, data)
	for layer in human.sprite.get_layers():
		assert_float(layer.pixel_size).is_equal_approx(0.05, 0.0001)
	human.free()


func test_generic_human_hides_facing_ring() -> void:
	var human := _spawn(HUMAN)
	assert_bool(human.facing_indicator.visible).is_false()
	human.free()


func test_player_is_a_human_with_player_controller() -> void:
	var player := _spawn(PLAYER)
	assert_object(player).is_instanceof(Human)
	assert_object(player.controller).is_instanceof(PlayerController)
	assert_bool(player.facing_indicator.visible).is_true()
	assert_bool(player.is_in_group(&"player")).is_true()
	player.free()


func test_dead_human_does_not_move() -> void:
	var human := _spawn(HUMAN)
	var brain := EntityController.new()
	brain.move_override = Vector2.RIGHT
	human.add_child(brain)
	human.controller = brain
	human.health.take_damage(1000.0)
	_step(human, 30)
	assert_float(human.velocity.x).is_equal(0.0)
	assert_float(human.global_position.x).is_equal_approx(0.0, 0.01)
	human.free()


func test_aim_wins_over_walking_direction() -> void:
	var human := _spawn(HUMAN)
	var brain := EntityController.new()
	brain.move_override = Vector2.UP
	brain.aim_override = Vector3.RIGHT
	human.add_child(brain)
	human.controller = brain
	_step(human, 10)
	assert_int(human.facing.facing).is_equal(FacingComponent.Direction.EAST)
	assert_vector(human.facing.aim_vector).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.001)
	assert_float(human.velocity.z).is_less(0.0)
	human.free()


func test_locked_facing_ignores_aim() -> void:
	var human := _spawn(HUMAN)
	var brain := EntityController.new()
	brain.aim_override = Vector3.RIGHT
	human.add_child(brain)
	human.controller = brain
	human.facing.locked = true
	_step(human, 2)
	assert_int(human.facing.facing).is_equal(FacingComponent.Direction.SOUTH)
	human.free()


const SWORD := preload("res://items/weapons/generic_sword.tres")


func _brain(human: Human) -> EntityController:
	var brain := EntityController.new()
	human.add_child(brain)
	human.controller = brain
	return brain


func test_starts_unarmed_with_unarmed_frames() -> void:
	var human := _spawn(HUMAN)
	assert_str(String(human.sprite_set)).is_equal("unarmed")
	assert_object(human.get_node("DirectionalSprite/SwordFront").sprite_frames).is_null()
	human.free()


func test_equipping_sword_swaps_sprite_set() -> void:
	var human := _spawn(HUMAN)
	human.weapon.equip(SWORD)
	assert_str(String(human.sprite_set)).is_equal("sword")
	assert_object(human.get_node("DirectionalSprite/SwordFront").sprite_frames).is_not_null()
	human.weapon.unequip()
	assert_str(String(human.sprite_set)).is_equal("unarmed")
	human.free()


func test_sword_attack_plays_attack_animation_and_locks_facing() -> void:
	var human := _spawn(HUMAN)
	human.weapon.equip(SWORD)
	var brain := _brain(human)
	brain.attack_override = true
	_step(human, 1)
	brain.attack_override = false
	_step(human, 2)
	assert_bool(human.attack.is_attacking()).is_true()
	assert_str(String(human.sprite.state)).is_equal("attack")
	assert_bool(human.facing.locked).is_true()
	human.free()


func test_unarmed_attack_keeps_idle_animation() -> void:
	var human := _spawn(HUMAN)
	var brain := _brain(human)
	brain.attack_override = true
	_step(human, 1)
	brain.attack_override = false
	_step(human, 2)
	assert_bool(human.attack.is_attacking()).is_true()
	assert_str(String(human.sprite.state)).is_equal("idle")
	human.free()


func test_sword_hits_human_in_front() -> void:
	var attacker := _spawn(HUMAN)
	attacker.weapon.equip(SWORD)
	attacker.weapon.known_skills = [&"swords"]
	var target := _spawn(HUMAN)
	target.global_position = Vector3(0, 0, -1)
	target.health.injury_ratio = 0.0
	var brain := _brain(attacker)
	brain.aim_override = Vector3.FORWARD
	await get_tree().physics_frame
	brain.attack_override = true
	_step(attacker, 1)
	brain.attack_override = false
	_step(attacker, 20)
	assert_float(target.health.current_health).is_less(target.health.max_health)
	assert_float(attacker.health.current_health).is_equal(attacker.health.max_health)
	assert_str(String(target.sprite.state)).is_equal("idle")
	target._physics_process(1.0 / 60.0)
	assert_str(String(target.sprite.state)).is_equal("hurt")
	attacker.free()
	target.free()


func test_death_plays_death_and_revive_restores() -> void:
	var human := _spawn(HUMAN)
	human.health.take_damage(10000.0)
	assert_str(String(human.sprite.state)).is_equal("death")
	human.revive()
	assert_bool(human.health.is_dead()).is_false()
	assert_float(human.health.current_health).is_equal(human.health.max_health)
	assert_str(String(human.sprite.state)).is_equal("idle")
	human.free()


func test_npc_sword_swing_draws_ground_slash() -> void:
	var human := _spawn(HUMAN)
	human.weapon.equip(SWORD)
	var brain := _brain(human)
	brain.aim_override = Vector3.LEFT
	brain.attack_override = true
	_step(human, 1)
	brain.attack_override = false
	_step(human, 1)
	var slash := human.get_node("SlashEffectComponent") as SlashEffectComponent
	assert_bool(slash.active).is_true()
	assert_float(slash.rotation.y).is_equal_approx(FacingComponent.yaw_of(Vector3.LEFT), 0.001)
	assert_bool(human.has_node("DirectionalSprite/Swing")).is_false()
	human.free()


func test_idle_plays_slower_from_data() -> void:
	var human := _spawn(HUMAN)
	_step(human, 1)
	assert_str(String(human.sprite.state)).is_equal("idle")
	assert_float(human.data.idle_animation_speed).is_less(1.0)
	assert_float(human.sprite.speed).is_equal_approx(human.data.idle_animation_speed, 0.001)
	human.free()
