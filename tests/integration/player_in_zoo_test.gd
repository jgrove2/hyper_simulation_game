extends GdUnitTestSuite
## The real zoo with the real player: spawning, camera-relative movement and
## the death screen hookup.

const ZOO := "res://world/zoo/zoo.tscn"


func before_test() -> void:
	SceneRouter.navigation_enabled = false


func after_test() -> void:
	SceneRouter.navigation_enabled = true
	get_tree().paused = false


func test_player_spawns_at_spawn_point() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Zoo
	assert_object(zoo.player).is_not_null()
	assert_vector(zoo.player.global_position).is_equal_approx(zoo.player_spawn.global_position, Vector3.ONE * 0.01)
	assert_object(zoo.camera_rig.target).is_same(zoo.player)


func test_forward_input_walks_north_and_faces_north() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Zoo
	var start := zoo.player.global_position
	zoo.player.controller.move_override = Vector2.UP
	await runner.simulate_frames(30)
	assert_float(zoo.player.global_position.z).is_less(start.z - 0.5)
	assert_int(zoo.player.facing.facing).is_equal(FacingComponent.Direction.NORTH)
	assert_bool(zoo.player.movement.is_moving).is_true()


func test_forward_after_camera_rotation_walks_west() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Zoo
	zoo.camera_rig.rotate_step(1)
	var start := zoo.player.global_position
	zoo.player.controller.move_override = Vector2.UP
	await runner.simulate_frames(30)
	assert_float(zoo.player.global_position.x).is_less(start.x - 0.5)
	assert_int(zoo.player.facing.facing).is_equal(FacingComponent.Direction.WEST)


func test_aim_turns_player_and_ring_while_walking() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Zoo
	zoo.player.controller.move_override = Vector2.UP
	zoo.player.controller.aim_override = Vector3(1, 0, 0.2)
	await runner.simulate_frames(10)
	assert_int(zoo.player.facing.facing).is_equal(FacingComponent.Direction.EAST)
	assert_float(zoo.player.facing_indicator.get_nub_position().x).is_greater(0.3)
	assert_bool(zoo.player.movement.is_moving).is_true()


func test_player_starts_with_fists_and_picks_up_sword() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Zoo
	assert_object(zoo.player.weapon.weapon).is_null()
	zoo.player.controller.move_override = Vector2.UP
	await runner.simulate_frames(60, 20)
	assert_str(String(zoo.player.weapon.get_active_weapon().id)).is_equal("generic_sword")
	assert_str(String(zoo.player.sprite_set)).is_equal("sword")


func test_player_sword_hits_training_dummy_which_revives() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Zoo
	zoo.dummy_respawn_delay = 0.1
	var dummy := zoo.training_dummy
	zoo.player.weapon.equip(load("res://items/weapons/generic_sword.tres"))
	zoo.player.global_position = dummy.global_position + Vector3(0, 0, 1)
	var brain := zoo.player.controller
	brain.aim_override = Vector3.FORWARD
	brain.attack_override = true
	await runner.simulate_frames(2)
	brain.attack_override = false
	await runner.simulate_frames(20, 20)
	assert_float(dummy.health.current_health).is_less(dummy.health.max_health)
	dummy.health.take_damage(10000.0)
	assert_bool(dummy.health.is_dead()).is_true()
	await runner.simulate_frames(20, 20)
	assert_bool(dummy.health.is_dead()).is_false()


func test_sword_kills_the_warthog() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Zoo
	var warthog := zoo.warthog
	zoo.player.weapon.equip(load("res://items/weapons/generic_sword.tres"))
	zoo.player.global_position = warthog.global_position + Vector3(1, 0, 0)
	var brain := zoo.player.controller
	brain.aim_override = Vector3.LEFT
	for swing in 12:
		brain.attack_override = true
		await runner.simulate_frames(2, 20)
		brain.attack_override = false
		await runner.simulate_frames(35, 20)
		if warthog.health.is_dead():
			break
	assert_bool(warthog.health.is_dead()).is_true()
	assert_str(String(warthog.sprite.state)).is_equal("death")


func test_player_death_shows_death_screen() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Zoo
	zoo.player.health.take_damage(10000.0)
	assert_bool(zoo.death_screen.visible).is_true()
