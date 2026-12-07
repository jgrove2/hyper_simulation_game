extends GdUnitTestSuite
## The real zoo with the real player: spawning, camera-relative movement and
## the death screen hookup.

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


## Disable nearby hostile controllers for tests of player behavior.
func _calm(runner: GdUnitSceneRunner) -> Game:
	var zoo := runner.scene() as Game
	_npc(zoo).controller = null
	var pack := zoo.world.get_node("%WolfSpawner") as Spawner
	for wolf in pack.get_alive():
		wolf.controller = null
	return zoo


func test_player_spawns_at_spawn_point() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	assert_object(zoo.player).is_not_null()
	assert_vector(zoo.player.global_position).is_equal_approx(
		zoo.world.player_spawn.global_position, Vector3.ONE * 0.01
	)
	assert_object(zoo.camera_rig.target).is_same(zoo.player)


func test_forward_input_walks_north_and_faces_north() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	var start := zoo.player.global_position
	zoo.player.controller.move_override = Vector2.UP
	await runner.simulate_frames(30)
	assert_float(zoo.player.global_position.z).is_less(start.z - 0.5)
	assert_int(zoo.player.facing.facing).is_equal(FacingComponent.Direction.NORTH)
	assert_bool(zoo.player.movement.is_moving).is_true()


func test_forward_after_camera_rotation_walks_west() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	zoo.camera_rig.look(Vector2(-90, 0))
	var start := zoo.player.global_position
	zoo.player.controller.move_override = Vector2.UP
	await runner.simulate_frames(30)
	assert_float(zoo.player.global_position.x).is_less(start.x - 0.5)
	assert_int(zoo.player.facing.facing).is_equal(FacingComponent.Direction.WEST)


func test_aim_turns_player_and_ring_while_walking() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	zoo.player.controller.move_override = Vector2.UP
	zoo.player.controller.aim_override = Vector3(1, 0, 0.2)
	await runner.simulate_frames(10)
	assert_int(zoo.player.facing.facing).is_equal(FacingComponent.Direction.EAST)
	assert_float(zoo.player.facing_indicator.get_nub_position().x).is_greater(0.3)
	assert_bool(zoo.player.movement.is_moving).is_true()


func test_player_is_the_void_creature_and_turns_to_the_ring() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	assert_object(zoo.player).is_instanceof(VoidCreature)
	assert_object(zoo.player.visual.get_model()).is_not_null()
	assert_object(_npc(zoo)).is_instanceof(VoidCreature)
	assert_vector(Vector2(zoo.player.visual.get_capture_viewport().size)).is_equal(Vector2(128, 128))
	# A diagonal aim: the 4-way facing snaps, the model turns all the way.
	var aim := Vector3(1, 0, -1).normalized()
	zoo.player.controller.aim_override = aim
	await runner.simulate_frames(30)
	assert_vector(zoo.player.visual.get_forward()).is_equal_approx(aim, Vector3.ONE * 0.01)
	(
		assert_vector(
			zoo.player.facing_indicator.get_nub_position().normalized() * Vector3(1, 0, 1)
		)
		. is_equal_approx(aim, Vector3.ONE * 0.05)
	)


func test_player_starts_with_fists_and_picks_up_sword() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	assert_object(zoo.player.weapon.weapon).is_null()
	var sword := zoo.world.get_node("%SwordPickup") as ItemPickup
	zoo.player.global_position = sword.global_position + Vector3(0, 0, 0.8)
	# PickupComponent works per physics tick, and rendered frames may not
	# contain one. physics_frame fires before a tick, so await it twice.
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_object(zoo.player.weapon.weapon).is_null()
	var prompt := zoo.player.get_node("PickupPrompt") as PickupPrompt
	# Standing next to it only rings it; holding show pickups names it.
	assert_bool(prompt.is_shown()).is_false()
	assert_bool(sword.highlighted).is_true()
	var pickups := zoo.player.get_node("PickupComponent") as PickupComponent
	zoo.player.controller.show_pickups_override = true
	pickups.update()
	assert_bool(prompt.is_shown()).is_true()
	assert_object(prompt.tag.pickup).is_same(sword)
	assert_bool(sword.highlighted).is_true()
	assert_str(prompt.tag.get_text()).is_equal("F Sword")
	zoo.player.controller.show_pickups_override = false
	pickups.update()
	assert_bool(prompt.is_shown()).is_false()
	# Interact puts it in the bag; the hands stay empty.
	var data := sword.item
	zoo.player.controller.interact_override = true
	pickups.update()
	zoo.player.controller.interact_override = false
	assert_int(pickups.inventory.count_of(data)).is_equal(1)
	assert_object(zoo.player.weapon.weapon).is_null()
	assert_object(zoo.player.weapon.get_active_weapon()).is_same(zoo.player.weapon.unarmed)


func test_inventory_screen_shows_picked_up_potions() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	var bag := zoo.player.get_node("InventoryComponent") as InventoryComponent
	var pickups := zoo.player.get_node("PickupComponent") as PickupComponent
	# The stacks of 3 potions and 2 breads lie around as single items.
	await runner.simulate_frames(40)  # let the pickups drop onto the ground
	var potion: ItemData = load("res://items/consumables/health_potion.tres")
	var potions: Array[ItemPickup] = []
	for node in get_tree().get_nodes_in_group(&"item_pickup"):
		var pickup := node as ItemPickup
		assert_int(pickup.count).is_equal(1)
		if pickup.item == potion:
			potions.append(pickup)
	assert_int(potions.size()).is_equal(3)
	for pickup in potions:
		if is_instance_valid(pickup):
			zoo.player.global_position = pickup.global_position * Vector3(1, 0, 1)
			pickups.refresh()
			assert_object(pickups.focused).is_same(pickup)
			assert_bool(pickups.interact()).is_true()
	assert_int(bag.count_of(potion)).is_equal(3)
	zoo.inventory_screen.open()
	assert_bool(get_tree().paused).is_true()
	assert_int(zoo.inventory_screen.cells.size()).is_equal(bag.get_slot_count())
	assert_str(zoo.inventory_screen.cells[0].get_count_text()).is_equal("3")
	assert_object(zoo.inventory_screen.preview.body).is_not_null()
	zoo.inventory_screen.close()


func test_player_sword_kills_the_npc_which_stays_dead() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	var npc := _npc(zoo)
	zoo.player.weapon.equip(load("res://items/weapons/generic_sword.tres"))
	zoo.player.weapon_visual.draw(false)
	zoo.player.global_position = npc.global_position + Vector3(0, 0, 0.95)
	var brain := zoo.player.controller
	brain.aim_override = Vector3.FORWARD
	# The blade itself has to touch: the combo's swings cross different
	# parts of the front, so give it the whole combo.
	for swing in 3:
		brain.attack_override = true
		await runner.simulate_frames(2)
		brain.attack_override = false
		await runner.simulate_frames(30, 20)
		if npc.health.current_health < npc.health.max_health:
			break
	assert_float(npc.health.current_health).is_less(npc.health.max_health)
	npc.health.take_damage(10000.0)
	assert_bool(npc.health.is_dead()).is_true()
	assert_bool(npc.ragdoll.is_active()).is_true()
	# Longer than the old training dummy once took to come back.
	for i in 270:
		await get_tree().physics_frame
	assert_bool(npc.health.is_dead()).is_true()
	assert_bool(npc.ragdoll.is_settled()).is_true()


func test_sword_kills_the_wolf() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	var wolf := _wolf(zoo)
	zoo.player.weapon.equip(load("res://items/weapons/generic_sword.tres"))
	zoo.player.weapon_visual.draw(false)
	zoo.player.global_position = wolf.global_position + Vector3(1, 0, 0)
	var brain := zoo.player.controller
	brain.aim_override = Vector3.LEFT
	# 14 per hit vs 90 HP needs 7 landed hits.
	for swing in 24:
		brain.attack_override = true
		await runner.simulate_frames(2, 20)
		brain.attack_override = false
		await runner.simulate_frames(35, 20)
		if wolf.health.is_dead():
			break
	assert_bool(wolf.health.is_dead()).is_true()
	assert_str(String(wolf.visual.state)).is_equal("death")
	assert_bool(wolf.ragdoll.is_active() or wolf.ragdoll.is_settled()).is_true()
	for i in 270:
		await get_tree().physics_frame
	assert_bool(wolf.health.is_dead()).is_true()
	assert_bool(wolf.ragdoll.is_settled()).is_true()


func test_wolf_sits_still_as_pixel_model() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	var wolf := _wolf(zoo)
	var start := wolf.global_position
	await runner.simulate_frames(30)
	assert_object(wolf.controller).is_null()
	assert_object(wolf.visual).is_instanceof(PixelModel)
	assert_vector(Vector2((wolf.visual as PixelModel).get_capture_viewport().size)).is_equal(
		Vector2(128, 128)
	)
	assert_float(wolf.global_position.distance_to(start)).is_less(0.05)


func test_player_death_shows_death_screen_after_the_ragdoll() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	zoo.player.health.take_damage(10000.0)
	assert_bool(zoo.player.ragdoll.is_active()).is_true()
	assert_bool(zoo.death_screen.visible).is_false()
	assert_bool(get_tree().paused).is_false()
	# At most max_wait, plus slack.
	var start := Time.get_ticks_msec()
	while not zoo.death_screen.visible and Time.get_ticks_msec() - start < 4000:
		await get_tree().process_frame
	assert_bool(zoo.death_screen.visible).is_true()
	assert_bool(get_tree().paused).is_true()


func test_dead_player_ignores_input() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	var start := zoo.player.global_position
	zoo.player.health.take_damage(10000.0)
	zoo.player.controller.move_override = Vector2.UP
	zoo.player.controller.attack_override = true
	await runner.simulate_frames(20)
	assert_vector(zoo.player.global_position).is_equal(start)
	assert_bool(zoo.player.attack.is_busy()).is_false()
	zoo.inventory_screen.open()
	assert_bool(zoo.inventory_screen.is_open()).is_false()


func test_looking_around_turns_the_player_only_when_armed_or_moving() -> void:
	var runner := scene_runner(ZOO)
	var zoo := _calm(runner)
	var player := zoo.player
	await runner.simulate_frames(5)
	var start := player.facing.aim_vector
	zoo.camera_rig.look(Vector2(90, 0))
	await runner.simulate_frames(10)
	assert_vector(player.facing.aim_vector).is_equal_approx(start, Vector3.ONE * 0.001)
	var sword: WeaponData = load("res://items/weapons/generic_sword.tres")
	player.weapon.equip(sword)
	player.weapon_visual.draw(false)
	await runner.simulate_frames(10)
	var forward := zoo.camera_rig.get_forward()
	assert_vector(player.facing.aim_vector).is_equal_approx(forward, Vector3.ONE * 0.001)
	player.weapon_visual.sheathe(false)
	zoo.camera_rig.look(Vector2(90, 0))
	await runner.simulate_frames(10)
	assert_vector(player.facing.aim_vector).is_equal_approx(forward, Vector3.ONE * 0.001)
