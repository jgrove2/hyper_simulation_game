extends GdUnitTestSuite
## The generic void NPC scene: the shared Character with the void NPC body
## and an editor-only stand-in look, made into someone by a config.

const VOID_NPC := preload("res://entities/characters/void_npc/void_npc.tscn")
const BODY := preload("res://entities/characters/void_npc/void_npc_body.tres")
const SWORDSMAN := preload("res://tests/fixtures/void_swordsman.tres")


func _place(config: CharacterData) -> Character:
	var npc := VOID_NPC.instantiate() as Character
	npc.character_data = config
	add_child(auto_free(npc))
	return npc


func test_without_config_it_is_a_plain_hostile_void_npc() -> void:
	var npc := _place(null)
	assert_object(npc.data).is_same(BODY)
	assert_object(npc.controller).is_instanceof(NpcController)
	assert_str(npc.get_display_name()).is_equal("Void NPC")


func test_placed_with_a_config_it_becomes_that_npc() -> void:
	var npc := _place(SWORDSMAN)
	assert_str(npc.get_display_name()).is_equal("Test Swordsman")
	assert_object(npc.data).is_same(BODY)
	assert_object(npc.get_appearance()).is_same(SWORDSMAN.appearance)
	assert_float((npc.controller as NpcController).parry_chance).is_equal(SWORDSMAN.parry_chance)
	assert_str(String(npc.equipment.get_equipped(EquipmentComponent.Slot.MAIN_HAND).id)).is_equal(
		"generic_sword"
	)


func test_editor_preview_is_gone_in_game() -> void:
	var npc := _place(SWORDSMAN)
	await await_idle_frame()
	assert_object(npc.get_node_or_null("EditorPreview")).is_null()


func test_swordsman_config_builds_the_void_npc_scene() -> void:
	var npc: Character = auto_free(SWORDSMAN.instantiate())
	assert_str(npc.scene_file_path).is_equal(VOID_NPC.resource_path)
	assert_object(npc.character_data).is_same(SWORDSMAN)


func test_void_swordsman_scene_is_the_swordsman_ready_to_drop() -> void:
	var scene := load("res://tests/fixtures/void_swordsman.tscn") as PackedScene
	var npc := scene.instantiate()
	add_child(auto_free(npc))
	assert_object((npc as Character).character_data).is_same(SWORDSMAN)
	assert_str((npc as Character).get_display_name()).is_equal("Test Swordsman")
