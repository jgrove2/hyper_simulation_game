extends GdUnitTestSuite
## Character keeps the nodes of the brain its CharacterData asks for.

const CHARACTER := preload("res://entities/characters/character.tscn")
const BRUTE := preload("res://entities/characters/void_brute/void_brute.tres")
const PLAYER := preload("res://entities/characters/player/player.tres")


func _character(data: CharacterData) -> Character:
	var character := CHARACTER.instantiate() as Character
	character.character_data = data
	add_child(auto_free(character))
	return character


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
	assert_bool(player.facing_indicator.visible).is_true()


func test_npc_brain_drops_the_player_nodes() -> void:
	var npc := _character(BRUTE)
	for path in ["PlayerController", "PickupComponent", "LootComponent", "PickupPrompt"]:
		assert_object(npc.get_node_or_null(path)).is_null()
	assert_object(npc.get_node_or_null("LootableComponent")).is_not_null()


func test_no_brain_stands_still() -> void:
	var data := CharacterData.new()
	data.brain = CharacterData.Brain.NONE
	var character := _character(data)
	assert_object(character.controller).is_null()
	assert_object(character.get_node_or_null("NpcController")).is_null()
	assert_object(character.get_node_or_null("PlayerController")).is_null()
