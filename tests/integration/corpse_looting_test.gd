extends GdUnitTestSuite
## The real zoo: killing the NPC drops its sword on the ground, its corpse
## becomes lootable, F opens the loot menu (paused), items move between the
## bags, and closing it resumes the game.

const ZOO := "res://game/game.tscn"
const SWORD := preload("res://items/weapons/generic_sword.tres")
const POTION := preload("res://items/consumables/health_potion.tres")
const VEST := preload("res://items/equipment/leather_vest.tres")



## The Void Brute the zoo's spawner made.
func _npc(game: Game) -> Character:
	return (game.world.get_node("%VoidBruteSpawner") as Spawner).get_creature() as Character


## The wolf the zoo's spawner made.
func _wolf(game: Game) -> Creature:
	return (game.world.get_node("%WolfSpawner") as Spawner).get_creature()

func before_test() -> void:
	SceneRouter.navigation_enabled = false


func after_test() -> void:
	SceneRouter.navigation_enabled = true
	get_tree().paused = false


func _physics_frames(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func test_kill_drop_loot_and_transfer() -> void:
	var runner := scene_runner(ZOO)
	var zoo := runner.scene() as Game
	var npc := _npc(zoo)
	npc.controller = null
	npc.weapon_visual.draw(false)
	var lootable := npc.get_node("LootableComponent") as LootableComponent
	var loot := zoo.player.get_node("LootComponent") as LootComponent
	var prompt := zoo.player.get_node("LootPrompt") as LootPrompt
	assert_bool(lootable.is_lootable()).is_false()

	# Kill it: the sword leaves its hand and falls to the ground.
	npc.health.take_damage(10000.0)
	await _physics_frames(2)
	var swords: Array = get_tree().get_nodes_in_group(&"item_pickup").filter(
		func(p: Node) -> bool:
			return (
				p is ItemPickup
				and p.item == SWORD
				and (
					(
						Vector2(
							p.global_position.x - npc.global_position.x,
							p.global_position.z - npc.global_position.z
						)
						. length()
					)
					< 3.0
				)
			)
	)
	assert_int(swords.size()).is_equal(1)
	var sword := swords[0] as ItemPickup
	assert_object(npc.weapon.weapon).is_null()
	for i in 480:
		await get_tree().physics_frame
		if npc.ragdoll.is_settled() and sword.is_settled():
			break
	assert_bool(npc.ragdoll.is_settled()).is_true()
	assert_bool(sword.is_settled()).is_true()
	assert_float(sword.global_position.y).is_less(0.4)

	# The corpse is lootable and holds the brute's gear and starter loot.
	assert_bool(lootable.is_lootable()).is_true()
	assert_int(npc.inventory.count_of(POTION)).is_equal(2)
	assert_int(npc.inventory.count_of(VEST)).is_equal(1)

	# Walk up to it from the side away from the sword, facing it: the body is
	# the better choice for F and the prompt names it.
	var corpse_at := lootable.get_world_position()
	var away := (corpse_at - sword.global_position) * Vector3(1, 0, 1)
	away = away.normalized() if away.length() > 0.01 else Vector3.BACK
	var from := corpse_at + away * 0.9
	zoo.player.global_position = Vector3(from.x, zoo.player.global_position.y, from.z)
	zoo.player.controller.aim_override = -away
	await _physics_frames(3)
	assert_object(loot.target).is_same(lootable)
	assert_str(prompt.get_text()).contains("Loot Void Brute")

	# F (pressed and let go) opens the loot menu and pauses the game.
	var brain := zoo.player.controller
	brain.interact_override = true
	brain.interact_held_override = true
	await _physics_frames(1)
	brain.interact_override = false
	brain.interact_held_override = false
	await _physics_frames(2)
	brain.interact_override = null
	brain.interact_held_override = null
	var screen := zoo.container_screen
	assert_bool(screen.is_open()).is_true()
	assert_bool(get_tree().paused).is_true()
	assert_object(screen.lootable).is_same(lootable)
	assert_bool(zoo.player.get_node("InventoryComponent").count_of(SWORD) == 0).is_true()

	# Drag the potions from the corpse into the player's bag.
	var bag := zoo.player.get_node("InventoryComponent") as InventoryComponent
	var potion_cell := -1
	for i in npc.inventory.get_slot_count():
		var stack := npc.inventory.get_slot(i)
		if stack != null and stack.item == POTION:
			potion_cell = i
	assert_int(potion_cell).is_not_equal(-1)
	var empty_cell := bag.get_stacks().size() + 5
	var data := screen.get_container_cell(potion_cell).get_payload()
	assert_bool(screen.handle_drop(data, screen.get_player_cell(empty_cell))).is_true()
	assert_object(bag.get_slot(empty_cell).item).is_same(POTION)
	assert_int(bag.get_slot(empty_cell).count).is_equal(2)
	assert_int(npc.inventory.count_of(POTION)).is_equal(0)
	# And something back the other way.
	var give := screen.get_player_cell(empty_cell).get_payload()
	assert_bool(screen.handle_drop(give, screen.get_container_cell(potion_cell))).is_true()
	assert_int(npc.inventory.count_of(POTION)).is_equal(2)
	ItemTransfer.move(npc.inventory, potion_cell, bag, empty_cell)

	# Still paused: nothing moved in the world while looting.
	var npc_place := npc.global_position
	await _physics_frames(5)
	assert_bool(get_tree().paused).is_true()
	assert_vector(npc.global_position).is_equal(npc_place)

	# Esc closes it and the game runs again.
	var escape := InputEventAction.new()
	escape.action = &"pause"
	escape.pressed = true
	screen._input(escape)
	assert_bool(screen.is_open()).is_false()
	assert_bool(get_tree().paused).is_false()
	assert_bool(zoo.get_node("PauseMenu").is_open()).is_false()
	assert_int(bag.count_of(POTION)).is_equal(2)
	# The sword is still on the ground to be picked up.
	assert_bool(is_instance_valid(sword) and sword.is_inside_tree()).is_true()
