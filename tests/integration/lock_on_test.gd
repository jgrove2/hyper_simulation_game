extends GdUnitTestSuite
## Witcher-style lock-on in the real zoo: locking, cycling, letting go, the
## dot, and the body and camera turning to the target. The wolves' arena has
## three wolves to lock onto; their brains are switched off so they hold still.

const ZOO := "res://game/game.tscn"


func before_test() -> void:
	SceneRouter.navigation_enabled = false


func after_test() -> void:
	SceneRouter.navigation_enabled = true
	get_tree().paused = false


## Puts the player in the middle of the wolves' arena with all hostiles calm.
func _setup(runner: GdUnitSceneRunner) -> Game:
	var zoo := runner.scene() as Game
	var npc := (zoo.world.get_node("%VoidPackSpawner") as Spawner).get_creature()
	npc.controller = null
	for wolf in _wolves(zoo):
		wolf.controller = null
	var arena := zoo.world.get_node("Arenas/Arena02") as Node3D
	zoo.player.global_position = arena.global_position + Vector3(0, 0.1, 0)
	_lock(zoo).handle_input = false
	return zoo


func _wolves(zoo: Game) -> Array[Creature]:
	return (zoo.world.get_node("%WolfSpawner") as Spawner).get_alive()


func _lock(zoo: Game) -> LockOnComponent:
	return zoo.player.get_node("LockOnComponent") as LockOnComponent


func _nearest(zoo: Game, among: Array[Creature]) -> Creature:
	var best: Creature = null
	for c in among:
		if best == null or c.global_position.distance_to(zoo.player.global_position) < best.global_position.distance_to(zoo.player.global_position):
			best = c
	return best


func test_lock_takes_the_nearest_wolf() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _setup(runner)
	await runner.simulate_frames(5)
	var lock := _lock(zoo)
	lock.view_cone_degrees = 180.0
	var wolves := _wolves(zoo)
	assert_int(wolves.size()).is_equal(3)
	assert_object(lock.lock_nearest()).is_same(_nearest(zoo, wolves))
	assert_bool(lock.is_locked()).is_true()


func test_first_lock_prefers_what_the_camera_looks_at() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _setup(runner)
	var wolves := _wolves(zoo)
	var center := zoo.player.global_position
	# One wolf close behind the camera, one further away in front of it.
	zoo.camera_rig.yaw = 0.0  # looking north (-Z)
	wolves[0].global_position = center + Vector3(0, 0, 2)
	wolves[1].global_position = center + Vector3(0, 0, -5)
	wolves[2].global_position = center + Vector3(6, 0, 4)
	await runner.simulate_frames(3)
	zoo.camera_rig.yaw = 0.0
	await runner.simulate_frames(1)
	assert_object(_lock(zoo).lock_nearest()).is_same(wolves[1])


func test_taps_cycle_through_every_wolf_and_hold_lets_go() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _setup(runner)
	await runner.simulate_frames(5)
	var lock := _lock(zoo)
	var dt := 1.0 / 60.0
	# Press: locks at once.
	lock.update_button(true, dt)
	var first := lock.target
	assert_object(first).is_not_null()
	lock.update_button(false, dt)
	assert_object(lock.target).is_same(first)
	# Each tap moves on to a wolf that hasn't had the lock yet.
	var seen: Array[Creature] = [first]
	for i in 2:
		lock.update_button(true, dt)
		lock.update_button(false, dt)
		assert_bool(seen.has(lock.target)).is_false()
		seen.append(lock.target)
	# Everyone had it: the next tap starts the round again.
	lock.update_button(true, dt)
	lock.update_button(false, dt)
	assert_bool(seen.has(lock.target)).is_true()
	assert_object(lock.target).is_not_same(seen[2])
	# Hold: lets go, and the let-go doesn't cycle.
	var frames := int(ceil(lock.release_hold_time / dt)) + 2
	lock.update_button(true, dt)
	for i in frames:
		lock.update_button(true, dt)
	assert_bool(lock.is_locked()).is_false()
	lock.update_button(false, dt)
	assert_bool(lock.is_locked()).is_false()


func test_killing_the_target_moves_the_lock_to_the_next_wolf() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _setup(runner)
	await runner.simulate_frames(5)
	var lock := _lock(zoo)
	var first := lock.lock_nearest()
	first.health.take_damage(100000.0)
	await runner.simulate_frames(2)
	assert_object(lock.target).is_not_null()
	assert_object(lock.target).is_not_same(first)
	assert_bool(lock.target.health.is_dead()).is_false()
	# The last one standing dies: nothing left to lock.
	for wolf in _wolves(zoo):
		if not wolf.health.is_dead():
			wolf.health.take_damage(100000.0)
	await runner.simulate_frames(2)
	assert_bool(lock.is_locked()).is_false()


func test_lock_lets_go_out_of_range() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _setup(runner)
	await runner.simulate_frames(5)
	var lock := _lock(zoo)
	var wolf := lock.lock_nearest()
	assert_object(wolf).is_not_null()
	zoo.player.global_position = wolf.global_position + Vector3(lock.keep_range + 2.0, 0.1, 0)
	await runner.simulate_frames(3)
	assert_bool(lock.is_locked()).is_false()


func test_body_and_camera_turn_to_the_target_and_the_dot_sits_on_it() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _setup(runner)
	var wolves := _wolves(zoo)
	var center := zoo.player.global_position
	wolves[0].global_position = center + Vector3(5, 0, 0)  # due east
	wolves[1].global_position = center + Vector3(-7, 0, 6)
	wolves[2].global_position = center + Vector3(-7, 0, -6)
	zoo.camera_rig.yaw = 0.0
	await runner.simulate_frames(3)
	var lock := _lock(zoo)
	lock.view_cone_degrees = 180.0
	assert_object(lock.lock_nearest()).is_same(wolves[0])
	assert_object(zoo.camera_rig.lock_target).is_same(wolves[0])
	await runner.simulate_frames(90)
	# Body faces east even standing still unarmed; swings follow the aim.
	assert_vector(zoo.player.facing.aim_vector).is_equal_approx(Vector3.RIGHT, Vector3.ONE * 0.1)
	assert_int(zoo.player.facing.facing).is_equal(FacingComponent.Direction.EAST)
	# The camera swung round behind the player, looking east at the wolf past
	# the player, pulled back, with the wolf in the picture.
	var rig := zoo.camera_rig
	var cam := rig.camera.global_position - zoo.player.global_position
	assert_float(absf(angle_difference(rig.yaw, -PI / 2.0))).is_less(0.15)
	assert_float(cam.x).is_less(-rig.lock_zoom_distance * 0.5)
	assert_float(absf(cam.z)).is_less(rig.shoulder_offset + 1.0)
	assert_float(rig.zoom_distance).is_greater_equal(rig.lock_zoom_distance - 0.2)
	assert_bool(rig.camera.is_position_in_frustum(LockOnComponent.center_of(wolves[0]))).is_true()
	# The dot is drawn over the wolf's middle.
	var marker := zoo.player.get_node("LockOnMarker") as LockOnMarker
	assert_bool(marker.dot.visible).is_true()
	var camera := zoo.get_viewport().get_camera_3d()
	var expected := camera.unproject_position(LockOnComponent.center_of(wolves[0]))
	assert_vector(marker.dot.position).is_equal_approx(expected, Vector2.ONE * 3.0)
	# Let go: dot hides, camera is free again.
	lock.release()
	await runner.simulate_frames(2)
	assert_bool(marker.dot.visible).is_false()
	assert_object(zoo.camera_rig.lock_target).is_null()
