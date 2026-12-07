extends GdUnitTestSuite

const SWORD := preload("res://items/weapons/generic_sword.tres")
const BREAD := preload("res://items/consumables/bread.tres")
const POTION := preload("res://items/consumables/health_potion.tres")


func before_test() -> void:
	SceneRouter.navigation_enabled = false


func after_test() -> void:
	SceneRouter.navigation_enabled = true
	SceneRouter.current_map = null
	SceneRouter.npc_test_draft = null
	SceneRouter.npc_test_library_path = ""
	SceneRouter.npc_test_dirty = false
	get_tree().paused = false


func test_author_npc_from_main_menu_and_return_from_zoo() -> void:
	var menu_runner := scene_runner(SceneRouter.MAIN_MENU_PATH)
	menu_runner.scene().get_node("%SettingsButton").pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.SETTINGS_PATH)
	var settings_runner := scene_runner(SceneRouter.last_requested_path)
	settings_runner.scene().get_node("%OpenButton").pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.ADMIN_TOOLS_PATH)
	var admin_runner := scene_runner(SceneRouter.last_requested_path)
	admin_runner.scene().get_node("%OpenButton").pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.NPC_CREATOR_PATH)

	var creator_runner := scene_runner(SceneRouter.last_requested_path)
	var creator := creator_runner.scene()
	creator.get_node("%DisplayName").text = "Gate Guard"
	var appearance := creator.get_node("%Appearance") as CharacterCustomization
	appearance.body_option.item_selected.emit(CharacterLook.Body.FEMALE)
	var main_hand := creator.get_node("%Slots").get_child(1) as OptionButton
	_choose_item(main_hand, SWORD)
	assert_object(appearance.preview.body.weapon.weapon).is_same(SWORD)
	var preview_rim := appearance.preview.body.visual.void_rim_strength
	assert_float(preview_rim).is_greater(0.0)
	creator.get_node("%AddBag").pressed.emit()
	var bag_row := creator.get_node("%BagRows").get_child(0)
	_choose_item(bag_row.get_child(0), BREAD)
	bag_row.get_child(1).value = 2
	creator.get_node("%AddPool").pressed.emit()
	var pool_row := creator.get_node("%PoolRows").get_child(0)
	_choose_item(pool_row.get_child(0), POTION)
	pool_row.get_child(1).value = 100
	pool_row.get_child(2).value = 3
	creator.get_node("%Test").pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.GAME_PATH)

	var game_runner := scene_runner(SceneRouter.last_requested_path)
	var game := game_runner.scene() as Game
	var npc := game.world.get_node("NpcPlaytest") as Character
	assert_str(npc.get_display_name()).is_equal("Gate Guard")
	assert_str(npc.data.model_scene.resource_path).ends_with("void_female.glb")
	assert_object(npc.weapon.weapon).is_same(SWORD)
	assert_float(npc.visual.void_rim_strength).is_equal(preview_rim)
	assert_float(npc.visual.void_rim_width).is_equal(appearance.preview.body.visual.void_rim_width)
	assert_int(npc.inventory.count_of(BREAD)).is_equal(2)
	assert_int(npc.inventory.count_of(POTION)).is_equal(3)
	game.pause_menu.main_menu_button.pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.NPC_CREATOR_PATH)
	var returned_runner := scene_runner(SceneRouter.last_requested_path)
	var returned := returned_runner.scene()
	assert_str(returned.get_node("%DisplayName").text).is_equal("Gate Guard")
	assert_float(returned.get_node("%PoolRows").get_child(0).get_child(2).value).is_equal(3.0)


func _choose_item(picker: OptionButton, item: ItemData) -> void:
	for index in picker.item_count:
		if picker.get_item_metadata(index) == item:
			picker.select(index)
			picker.item_selected.emit(index)
			return
