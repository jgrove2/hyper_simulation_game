extends GdUnitTestSuite
## LootableComponent (a container: corpse or chest) and the player's
## LootComponent: reach, facing, sharing interact with item pickups, and
## asking for the loot menu.

const PLAYER := preload("res://entities/characters/player/player.tres")
const PICKUP := preload("res://entities/pickups/item_pickup.tscn")
const POTION := preload("res://items/consumables/health_potion.tres")
const BREAD := preload("res://items/consumables/bread.tres")

var _player: VoidCreature
var _loot: LootComponent
var _pickups: PickupComponent
var _bodies: Array[Node3D] = []


func before_test() -> void:
	_player = PLAYER.instantiate() as VoidCreature
	add_child(_player)
	_player.set_physics_process(false)
	_loot = _player.get_node("LootComponent") as LootComponent
	_loot.set_physics_process(false)
	_pickups = _player.get_node("PickupComponent") as PickupComponent
	_pickups.set_physics_process(false)
	# Facing north (-Z).
	_player.facing.face_towards(Vector3.FORWARD)


func after_test() -> void:
	_player.free()
	for node in get_tree().get_nodes_in_group(&"item_pickup"):
		node.free()
	for body in _bodies:
		if is_instance_valid(body):
			body.free()
	_bodies.clear()


## A container at [param pos]: a body with a bag and a LootableComponent.
## With [param corpse] it has health and opens only once dead.
func _container(pos: Vector3, corpse: bool = false, display: String = "") -> LootableComponent:
	var body := Node3D.new()
	body.name = "Chest"
	var bag := InventoryComponent.new()
	bag.name = "InventoryComponent"
	body.add_child(bag)
	var lootable := LootableComponent.new()
	lootable.name = "LootableComponent"
	lootable.inventory = bag
	lootable.display_name = display
	if corpse:
		var health := HealthComponent.new()
		health.name = "HealthComponent"
		body.add_child(health)
		lootable.health = health
	body.add_child(lootable)
	add_child(body)
	_bodies.append(body)
	body.global_position = pos
	return lootable


func _kill(lootable: LootableComponent) -> void:
	lootable.health.take_damage(10000.0)


func _spawn_item(item: ItemData, pos: Vector3) -> ItemPickup:
	var pickup := PICKUP.instantiate() as ItemPickup
	pickup.item = item
	pickup.freeze = true
	add_child(pickup)
	pickup.global_position = pos
	return pickup


## Interact pressed then let go, one update each.
func _tap_interact() -> void:
	var brain := _player.controller
	brain.interact_override = true
	brain.interact_held_override = true
	_loot.update()
	brain.interact_override = false
	brain.interact_held_override = false
	_loot.update()
	brain.interact_override = null
	brain.interact_held_override = null


# --- LootableComponent ---------------------------------------------------------


func test_lootable_joins_group_and_names_itself() -> void:
	var chest := _container(Vector3(20, 0, 0), false, "Old Chest")
	assert_bool(chest.is_in_group(&"lootable")).is_true()
	assert_str(chest.get_display_name()).is_equal("Old Chest")
	chest.display_name = ""
	assert_str(chest.get_display_name()).is_equal("Container")
	assert_object(chest.body).is_same(chest.get_parent())
	assert_vector(chest.get_world_position()).is_equal_approx(
		Vector3(20, 0, 0), Vector3.ONE * 0.001
	)


func test_chest_is_always_lootable_while_enabled() -> void:
	var chest := _container(Vector3(20, 0, 0))
	assert_bool(chest.is_lootable()).is_true()
	var flips: Array[bool] = []
	chest.lootable_changed.connect(func(on: bool) -> void: flips.append(on))
	chest.enabled = false
	assert_bool(chest.is_lootable()).is_false()
	assert_array(flips).contains_exactly([false])


func test_corpse_is_lootable_only_once_dead() -> void:
	var corpse := _container(Vector3(20, 0, 0), true)
	assert_bool(corpse.is_lootable()).is_false()
	var flips: Array[bool] = []
	corpse.lootable_changed.connect(func(on: bool) -> void: flips.append(on))
	_kill(corpse)
	assert_bool(corpse.is_lootable()).is_true()
	assert_array(flips).contains_exactly([true])


func test_empty_follows_the_bag_and_open_state_is_reported() -> void:
	var chest := _container(Vector3(20, 0, 0))
	assert_bool(chest.is_empty()).is_true()
	chest.inventory.add_item(BREAD)
	assert_bool(chest.is_empty()).is_false()
	var events: Array[String] = []
	chest.opened.connect(func() -> void: events.append("opened"))
	chest.closed.connect(func() -> void: events.append("closed"))
	chest.notify_opened()
	assert_bool(chest.is_open).is_true()
	chest.notify_closed()
	assert_bool(chest.is_open).is_false()
	assert_array(events).contains_exactly(["opened", "closed"])


func test_creature_container_is_found_at_its_hips() -> void:
	# A dead NPC's ragdoll lands away from its origin; reach is measured from
	# the model's root bone.
	var npc := (load("res://entities/characters/character.tscn") as PackedScene).instantiate() as Character
	add_child(auto_free(npc))
	npc.global_position = Vector3(30, 0, 0)
	var lootable := npc.get_node("LootableComponent") as LootableComponent
	var at := lootable.get_world_position()
	assert_float(Vector2(at.x - 30.0, at.z).length()).is_less(0.5)
	assert_float(at.y).is_greater(0.3)


# --- LootComponent -------------------------------------------------------------


func test_targets_nearest_lootable_in_reach() -> void:
	var near := _container(_player.global_position + Vector3(0, 0, -1.0))
	_container(_player.global_position + Vector3(0, 0, -1.6))
	_loot.update()
	assert_object(_loot.target).is_same(near)


func test_nothing_targeted_out_of_reach_or_not_lootable() -> void:
	_container(_player.global_position + Vector3(0, 0, -(_loot.reach + 0.3)))
	var corpse := _container(_player.global_position + Vector3(1, 0, 0), true)
	_loot.update()
	assert_object(_loot.target).is_null()
	_kill(corpse)
	_loot.update()
	assert_object(_loot.target).is_same(corpse)


func test_facing_breaks_ties() -> void:
	var ahead := _container(_player.global_position + Vector3(0, 0, -1.2))
	var behind := _container(_player.global_position + Vector3(0, 0, 1.1))
	_loot.update()
	assert_object(_loot.target).is_same(ahead)
	_player.facing.face_towards(Vector3.BACK)
	_loot.update()
	assert_object(_loot.target).is_same(behind)


func test_letting_go_of_interact_asks_to_open_target() -> void:
	var chest := _container(_player.global_position + Vector3(0, 0, -1))
	var asked: Array = []
	_loot.loot_requested.connect(func(t: LootableComponent) -> void: asked.append(t))
	_tap_interact()
	assert_array(asked).contains_exactly([chest])


func test_cancel_waits_for_interact_to_be_let_go() -> void:
	_container(_player.global_position + Vector3(0, 0, -1))
	var asked: Array = []
	_loot.loot_requested.connect(func(t: LootableComponent) -> void: asked.append(t))
	var brain := _player.controller
	# The menu was closed with F: it is still down when the game resumes.
	_loot.cancel()
	brain.interact_override = true
	brain.interact_held_override = true
	_loot.update()
	brain.interact_override = false
	brain.interact_held_override = false
	_loot.update()
	assert_array(asked).is_empty()
	_tap_interact()
	assert_int(asked.size()).is_equal(1)


func test_container_ahead_beats_item_and_suppresses_pickup_focus() -> void:
	var chest := _container(_player.global_position + Vector3(0, 0, -0.8))
	_spawn_item(POTION, _player.global_position + Vector3(0, 0, 1.4))
	_loot.update()
	_pickups.update()
	assert_object(_loot.target).is_same(chest)
	assert_bool(_pickups.suppressed).is_true()
	assert_object(_pickups.focused).is_null()
	# Interact opens the chest and takes nothing.
	_player.controller.interact_override = true
	_player.controller.interact_held_override = true
	_loot.update()
	_pickups.update()
	_player.controller.interact_override = false
	_player.controller.interact_held_override = false
	_loot.update()
	_pickups.update()
	assert_int(_player.get_node("InventoryComponent").count_of(POTION)).is_equal(0)


func test_item_ahead_beats_container_behind() -> void:
	_container(_player.global_position + Vector3(0, 0, 1.0))
	var potion := _spawn_item(POTION, _player.global_position + Vector3(0, 0, -1.0))
	_loot.update()
	_pickups.update()
	assert_object(_loot.target).is_null()
	assert_bool(_pickups.suppressed).is_false()
	assert_object(_pickups.focused).is_same(potion)


func test_holding_show_pickups_leaves_interact_to_items() -> void:
	_container(_player.global_position + Vector3(0, 0, -0.8))
	_spawn_item(POTION, _player.global_position + Vector3(0, 0, 1.4))
	_player.controller.show_pickups_override = true
	_pickups.update()
	_loot.update()
	_pickups.update()
	assert_object(_loot.target).is_null()
	assert_object(_pickups.focused).is_not_null()


func test_dead_player_loots_nothing() -> void:
	_container(_player.global_position + Vector3(0, 0, -1))
	_player.health.take_damage(10000.0)
	_loot.update()
	assert_object(_loot.target).is_null()
	assert_bool(_loot.open_target()).is_false()


func test_own_lootable_is_never_a_target() -> void:
	var own := LootableComponent.new()
	own.inventory = _player.get_node("InventoryComponent")
	_player.add_child(own)
	_loot.update()
	assert_object(_loot.target).is_null()
	own.free()


func test_loot_prompt_names_the_target() -> void:
	var prompt := _player.get_node("LootPrompt") as LootPrompt
	assert_bool(prompt.is_shown()).is_false()
	var corpse := _container(_player.global_position + Vector3(0, 0, -1), true, "Test Swordsman")
	_kill(corpse)
	_loot.update()
	assert_bool(prompt.is_shown()).is_true()
	assert_str(prompt.get_text()).is_equal("F Loot Test Swordsman (empty)")
	corpse.inventory.add_item(BREAD)
	prompt.refresh()
	assert_str(prompt.get_text()).is_equal("F Loot Test Swordsman")
	_player.global_position += Vector3(10, 0, 0)
	_loot.update()
	assert_bool(prompt.is_shown()).is_false()
