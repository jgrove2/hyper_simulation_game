extends GdUnitTestSuite
## The real NPC in the real zoo: navigation, fighting and going home.

const ZOO := "res://game/game.tscn"



## The Void Soldier the zoo's spawner made.
func _npc(game: Game) -> Character:
	return (game.world.get_node("%VoidPackSpawner") as Spawner).get_creature() as Character


## The wolf the zoo's spawner made.
func _wolf(game: Game) -> Creature:
	return (game.world.get_node("%WolfSpawner") as Spawner).get_creature()

func before_test() -> void:
	SceneRouter.navigation_enabled = false


func after_test() -> void:
	SceneRouter.navigation_enabled = true
	get_tree().paused = false


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


## The navigation map synchronizes in the background.
func _navigation_ready(zoo: Game) -> void:
	for i in 120:
		await get_tree().physics_frame
		if _path(zoo, Vector3(1, 0, -4), Vector3(3, 0, -4)).size() >= 2:
			return


func _path(zoo: Game, from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(zoo.get_world_3d().navigation_map, from, to, true)


func test_navigation_covers_the_ground_but_not_the_crates() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Game
	_npc(zoo).controller = null
	await _navigation_ready(zoo)
	var map := zoo.get_world_3d().navigation_map
	for crate: Node3D in zoo.world.get_node("Props").get_children():
		var closest := NavigationServer3D.map_get_closest_point(
			map, crate.global_position * Vector3(1, 0, 1)
		)
		assert_float(NpcController.flat_distance(closest, crate.global_position)).is_greater_equal(
			0.7
		)
		# Nothing to walk on up there.
		assert_float(closest.y).is_less_equal(0.5)
	var home := (zoo.world.get_node("%VoidPackSpawner") as Node3D).global_position
	for point in [Vector3(15, 0, 15), Vector3(-15, 0, -15), Vector3(0, 0, -5), home]:
		var closest := NavigationServer3D.map_get_closest_point(map, point)
		assert_float(NpcController.flat_distance(closest, point)).is_less(0.05)


func test_paths_go_around_a_crate() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Game
	_npc(zoo).controller = null
	await _navigation_ready(zoo)
	var crate := zoo.world.get_node("Props/Crate1") as Node3D
	var path := _path(zoo, crate.position + Vector3(-2, -0.5, 0), crate.position + Vector3(2, -0.5, 0))
	assert_int(path.size()).is_greater(2)
	for i in path.size() - 1:
		for s in 11:
			var point := path[i].lerp(path[i + 1], s / 10.0) - crate.global_position
			assert_float(maxf(absf(point.x), absf(point.z))).is_greater(0.74)


func test_npc_walks_around_a_crate_to_reach_the_player() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Game
	var crate := (zoo.world.get_node("Props/Crate1") as Node3D).global_position * Vector3(1, 0, 1)
	zoo.player.global_position = crate + Vector3(2.5, 0, 0)
	_npc(zoo).global_position = crate + Vector3(-2, 0, 0)
	_npc(zoo).weapon_visual.draw(false)
	var widest := 0.0
	var brain := _npc(zoo).controller as NpcController
	for i in 360:
		await get_tree().physics_frame
		widest = maxf(widest, absf(_npc(zoo).global_position.z - crate.z))
		if brain.state == NpcController.State.ATTACK:
			break
	assert_int(brain.state).is_equal(NpcController.State.ATTACK)
	assert_float(widest).is_greater(0.7)


func test_npc_leaves_a_player_at_the_spawn_alone() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Game
	var brain := _npc(zoo).controller as NpcController
	(
		assert_float(
			NpcController.flat_distance(_npc(zoo).global_position, zoo.world.player_spawn.global_position)
		)
		. is_greater(brain.notice_distance + 1.0)
	)
	await _ticks(60)
	assert_int(brain.state).is_equal(NpcController.State.IDLE)
	assert_bool(_npc(zoo).weapon_visual.drawn).is_true()


func test_npc_notices_draws_and_hits_the_player_with_light_attacks() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Game
	_npc(zoo).weapon_visual.sheathe(false)
	assert_bool(_npc(zoo).weapon_visual.drawn).is_false()
	zoo.player.global_position = _npc(zoo).global_position + Vector3(0, 0, 5)
	var kinds: Array = []
	_npc(zoo).attack.attack_started.connect(func(kind: int) -> void: kinds.append(kind))
	for i in 600:
		await get_tree().physics_frame
		if kinds.size() >= 2 and not _npc(zoo).attack.is_busy():
			break
	assert_bool(_npc(zoo).weapon_visual.drawn).is_true()
	assert_float(zoo.player.health.current_health).is_less(zoo.player.health.max_health)
	for kind in kinds:
		assert_int(kind).is_equal(WeaponComponent.AttackKind.LIGHT)


func test_npc_goes_home_when_the_player_gets_away() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Game
	var brain := _npc(zoo).controller as NpcController
	zoo.player.global_position = _npc(zoo).global_position + Vector3(0, 0, 5)
	await _ticks(60)
	var home := brain.home_position
	_npc(zoo).global_position = home + Vector3(4, 0, 3)
	zoo.player.global_position = zoo.world.player_spawn.global_position
	for i in 600:
		await get_tree().physics_frame
		if brain.state == NpcController.State.IDLE:
			break
	assert_int(brain.state).is_equal(NpcController.State.IDLE)
	(
		assert_float(NpcController.flat_distance(_npc(zoo).global_position, home))
		. is_less(0.6)
	)
