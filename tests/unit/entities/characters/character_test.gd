extends GdUnitTestSuite
## The shared Character scene made into the player or an NPC by its
## CharacterData, keeping only the nodes of the brain the data asks for.

const NPC := preload("res://entities/characters/character.tscn")
const SWORDSMAN := preload("res://tests/fixtures/void_swordsman.tres")
const PLAYER := preload("res://entities/characters/player/player.tres")


func _npc(profile: CharacterData) -> Character:
	var npc := NPC.instantiate() as Character
	npc.character_data = profile
	add_child(auto_free(npc))
	return npc


func test_scene_is_a_void_creature_with_brain_and_bag_but_no_pickups() -> void:
	var npc := _npc(null)
	assert_object(npc).is_instanceof(VoidCreature)
	assert_object(npc.controller).is_instanceof(NpcController)
	assert_bool(npc.is_in_group(&"npc")).is_true()
	assert_bool(npc.is_in_group(&"player")).is_false()
	assert_object(npc.get_node_or_null("PickupComponent")).is_null()
	var brain := npc.controller as NpcController
	for part in [
		brain.body,
		brain.agent,
		brain.health,
		brain.stamina,
		brain.movement,
		brain.facing,
		brain.weapon,
		brain.weapon_visual,
		brain.attack
	]:
		assert_object(part).is_not_null()
	assert_object(npc.weapon.get_active_weapon()).is_same(npc.weapon.unarmed)


func test_profile_applies_body_look_and_gear() -> void:
	var npc := _npc(SWORDSMAN)
	assert_object(npc.data).is_same(SWORDSMAN.body)
	assert_float(npc.health.current_health).is_equal(SWORDSMAN.body.max_health)
	assert_float(npc.health.max_health).is_equal(SWORDSMAN.body.max_health)
	assert_str(npc.get_display_name()).is_equal("Test Swordsman")
	assert_object(npc.get_appearance()).is_same(SWORDSMAN.appearance)
	assert_object(npc.appearance_component.appearance).is_same(SWORDSMAN.appearance)
	(
		assert_int(npc.appearance_component.get_shape_nodes(VoidBodyShape.Region.FACE).size())
		. is_greater(0)
	)
	assert_str(String(npc.equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND).id)).is_equal(
		"generic_sword"
	)
	assert_str(String(npc.equipment.get_equipped(EquipmentComponent.Slot.BODY).id)).is_equal(
		"leather_vest"
	)
	assert_str(String(npc.equipment.get_equipped(EquipmentComponent.Slot.HEAD).id)).is_equal(
		"leather_cap"
	)
	assert_float(npc.hurtbox.armor).is_equal(npc.equipment.get_total_armor())
	assert_bool(npc.weapon_visual.drawn).is_false()


func test_swordsman_looks_unlike_the_player() -> void:
	assert_bool(SWORDSMAN.unique).is_true()
	assert_int(SWORDSMAN.appearance.skin_shade).is_equal(VoidAppearance.SkinShade.NIGHT)
	assert_float(SWORDSMAN.appearance.eye_color.r).is_greater(SWORDSMAN.appearance.eye_color.b)
	assert_int(SWORDSMAN.appearance.face_shape.region).is_equal(VoidBodyShape.Region.FACE)


func test_profile_body_can_be_applied_to_a_ready_creature() -> void:
	var npc := _npc(null)
	SWORDSMAN.apply_body(npc)
	assert_float(npc.health.current_health).is_equal(SWORDSMAN.body.max_health)
	assert_object(npc.appearance_component.appearance).is_same(SWORDSMAN.appearance)


func test_empty_profile_keeps_the_scene_defaults() -> void:
	var npc := _npc(CharacterData.new())
	assert_object(npc.data).is_not_null()
	assert_object(npc.weapon.weapon).is_null()
	assert_bool(npc.inventory.is_empty()).is_true()


func test_two_npcs_share_a_profile_but_not_state() -> void:
	var first := _npc(SWORDSMAN)
	var second := _npc(SWORDSMAN)
	first.health.take_damage(50.0)
	first.equipment.unequip(EquipmentComponent.Slot.BODY)
	assert_float(second.health.current_health).is_equal(SWORDSMAN.body.max_health)
	assert_object(second.equipment.get_equipped(EquipmentComponent.Slot.BODY)).is_not_null()


func test_player_data_gives_the_player_brain_and_pickups() -> void:
	var player := PLAYER.instantiate() as Character
	add_child(auto_free(player))
	assert_object(player.controller).is_instanceof(PlayerController)
	assert_bool(player.is_in_group(&"player")).is_true()
	assert_bool(player.is_in_group(&"npc")).is_false()
	for path in ["PickupComponent", "LootComponent", "PickupPrompt", "StunVignette"]:
		assert_object(player.get_node_or_null(path)).is_not_null()
	for path in [
		"NpcController", "NavigationAgent3D", "LootableComponent", "DropOnDeathComponent"
	]:
		assert_object(player.get_node_or_null(path)).is_null()
	assert_bool(player.facing_indicator.visible).is_false()


func test_npc_brain_drops_the_player_nodes() -> void:
	var npc := _npc(SWORDSMAN)
	for path in ["PlayerController", "PickupComponent", "LootComponent", "PickupPrompt"]:
		assert_object(npc.get_node_or_null(path)).is_null()
	assert_object(npc.get_node_or_null("LootableComponent")).is_not_null()


func test_no_brain_stands_still() -> void:
	var data := CharacterData.new()
	data.brain = CharacterData.Brain.NONE
	var character := _npc(data)
	assert_object(character.controller).is_null()
	assert_object(character.get_node_or_null("NpcController")).is_null()
	assert_object(character.get_node_or_null("PlayerController")).is_null()
