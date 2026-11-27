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


func test_player_death_shows_death_screen() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Zoo
	zoo.player.health.take_damage(10000.0)
	assert_bool(zoo.death_screen.visible).is_true()
