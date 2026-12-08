extends GdUnitTestSuite

const MODEL := "res://assets/items/weapons/sword/sword_pack.glb"
const CUSTOM_ICON := preload("res://assets/items/icons/generic_spear.png")
const WEAPON_SPAWN := preload("res://worlds/shared/spawner/weapon_spawn_point.tscn")

var _id: StringName
var _draft_path: String
var _published_path: String
var _had_draft_directory: bool


func before_test() -> void:
	SceneRouter.navigation_enabled = false
	_id = StringName("intake_test_" + Crypto.new().generate_random_bytes(8).hex_encode())
	_draft_path = WeaponCatalog.DRAFT_DIRECTORY.path_join(String(_id) + ".tres")
	_published_path = WeaponCatalog.published_path(_id)
	_had_draft_directory = DirAccess.dir_exists_absolute(WeaponCatalog.DRAFT_DIRECTORY)


func after_test() -> void:
	SceneRouter.navigation_enabled = true
	SceneRouter.current_map = null
	SceneRouter.weapon_test_id = &""
	get_tree().paused = false
	for path in [_draft_path, _published_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	if not _had_draft_directory:
		DirAccess.remove_absolute(WeaponCatalog.DRAFT_DIRECTORY)


func test_a_draft_needs_publication_to_reach_the_npc_builder_and_zoo() -> void:
	var intake := scene_runner(SceneRouter.WEAPON_INTAKE_PATH).scene()
	intake._id.text = String(_id)
	intake._id.text_changed.emit(intake._id.text)
	intake._display_name.text = "Intake test sword"
	intake._display_name.text_changed.emit(intake._display_name.text)
	intake._select_model(MODEL)
	var preview = intake._preview
	var original_blade: PackedVector3Array = preview._blade_segments()[0]
	var original_height := WeaponVisualComponent.mesh_extent(preview._weapon).size.y
	intake._stats["model_scale"].value = 0.5
	var scaled_blade: PackedVector3Array = preview._blade_segments()[0]
	var scaled_reach := scaled_blade[0].distance_to(scaled_blade[1])
	assert_float(scaled_reach).is_equal_approx(original_blade[0].distance_to(original_blade[1]) * 0.5, 0.001)
	var skeleton: Skeleton3D = preview._skeleton
	for side: StringName in [&"Left", &"Right"]:
		var finger: int = preview._fists._bone(skeleton, side)
		assert_int(finger).is_greater_equal(0)
		assert_bool(skeleton.get_bone_pose_rotation(finger).is_equal_approx(
			skeleton.get_bone_rest(finger).basis.get_rotation_quaternion()
		)).is_false()
	intake._select_icon(CUSTOM_ICON.resource_path)
	assert_object(intake._icon_preview.texture).is_same(CUSTOM_ICON)
	intake.get_node("%Save").pressed.emit()
	assert_bool(FileAccess.file_exists(_draft_path)).is_true()
	assert_object(WeaponCatalog.find(_id)).is_null()
	assert_bool(intake.get_node("%SpawnInZoo").disabled).is_true()

	var rejected := auto_free(WEAPON_SPAWN.instantiate()) as ItemPickup
	rejected.weapon_id = _id
	add_child(rejected)
	assert_bool(rejected.is_queued_for_deletion()).is_true()
	var draft_creator := scene_runner(SceneRouter.NPC_CREATOR_PATH).scene()
	var draft_slot := draft_creator.get_node("%Slots").get_child(1) as OptionButton
	assert_int(_weapon_index(draft_slot, _id)).is_equal(-1)

	intake._load_weapon(_draft_path)
	assert_float(intake._stats["model_scale"].value).is_equal(0.5)
	assert_object(intake._icon_preview.texture).is_same(CUSTOM_ICON)
	intake.get_node("%Publish").pressed.emit()
	var published := WeaponCatalog.find(_id)
	assert_object(published).is_not_null()
	assert_float(published.model_scale).is_equal(0.5)
	assert_object(published.icon).is_same(CUSTOM_ICON)
	assert_str(published.resource_path).is_equal(_published_path)

	var creator := scene_runner(SceneRouter.NPC_CREATOR_PATH).scene()
	var slot := creator.get_node("%Slots").get_child(1) as OptionButton
	var choice := _weapon_index(slot, _id)
	assert_int(choice).is_greater_equal(0)
	slot.select(choice)
	slot.item_selected.emit(choice)
	assert_str(String(creator._draft.loadout.main_hand_weapon_id)).is_equal(String(_id))
	assert_object(creator._draft.loadout.equipped_items()[0]).is_same(published)
	var appearance := creator.get_node("%Appearance") as CharacterCustomization
	var equipped_visual := appearance.preview.body.weapon_visual
	equipped_visual.draw(false)
	var equipped_blade := equipped_visual.get_blade_segment()
	assert_float(equipped_blade[0].distance_to(equipped_blade[1])).is_equal_approx(scaled_reach, 0.001)

	intake.get_node("%SpawnInZoo").pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.GAME_PATH)
	var game := scene_runner(SceneRouter.GAME_PATH).scene() as Game
	var pickup := game.world.get_node("WeaponPlaytest") as ItemPickup
	assert_object(pickup.item).is_same(published)
	assert_float(pickup.get_box_size().y).is_equal_approx(original_height * 0.5, 0.001)
	var tag := auto_free(LootTag.new()) as LootTag
	add_child(tag)
	tag.show_pickup(pickup)
	assert_object(tag.icon_rect.texture).is_same(CUSTOM_ICON)
	assert_bool(pickup.give_to(game.player.inventory)).is_true()
	assert_object(ItemIcons.get_icon(game.player.inventory.get_slot(0).item)).is_same(CUSTOM_ICON)

	var chest := game.world.get_node("TrainingGround/Display/StorageChest/LootableComponent") as LootableComponent
	assert_bool(game.container_screen.open_container(chest)).is_true()
	assert_object(game.container_screen.get_player_cell(0).get_icon_texture()).is_same(CUSTOM_ICON)
	assert_bool(game.container_screen.send_to_other_side(game.container_screen.get_player_cell(0))).is_true()
	assert_object(game.container_screen.get_container_cell(0).get_icon_texture()).is_same(CUSTOM_ICON)
	game.container_screen.close()

	intake._clear_icon()
	intake.get_node("%Save").pressed.emit()
	assert_object(WeaponCatalog.find(_id).icon).is_same(CUSTOM_ICON)
	intake.get_node("%Publish").pressed.emit()
	assert_object(WeaponCatalog.find(_id).icon).is_null()
	assert_bool(ItemIcons.is_render(ItemIcons.get_icon(WeaponCatalog.find(_id)))).is_true()
	game.pause_menu.main_menu_button.pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.WEAPON_INTAKE_PATH)


func test_preview_hits_the_void_npc_without_depleting_health() -> void:
	var intake := scene_runner(SceneRouter.WEAPON_INTAKE_PATH).scene()
	intake._load_weapon("res://items/weapons/generic_sword.tres")
	var preview = intake._preview
	var npc: Character = preview._target
	var target_distance := npc.position.z
	var weapon: WeaponData = intake._draft
	var swing := weapon.light_attacks[0]
	var starting_damage := weapon.base_damage
	var impacts: Array[float] = []
	var hurtboxes: Array[HurtboxComponent] = []
	preview.hit_registered.connect(func(_time: float, damage: float) -> void:
		impacts.append(damage)
	)
	preview._hitbox.contact_made.connect(func(target: HurtboxComponent, _hit: HitData, _damage: float) -> void:
		hurtboxes.append(target)
	)
	preview.select_clip(preview.find_clip(swing.clip), swing, false)
	preview.speed = 1.5

	preview.play_pause()
	await _wait_for_playback(preview)
	weapon.base_damage = npc.health.max_health * 10.0
	preview.play_pause()
	await _wait_for_playback(preview)

	assert_array(hurtboxes).contains_exactly([npc.hurtbox, npc.hurtbox])
	assert_array(impacts).contains_exactly([starting_damage, weapon.base_damage])
	assert_float(npc.health.current_health).is_equal(npc.health.max_health)
	assert_float(npc.position.x).is_equal_approx(0.0, 0.001)
	assert_float(npc.position.z).is_equal_approx(target_distance, 0.001)
	assert_bool(npc.is_on_floor()).is_true()
	assert_str(String(npc.receiver.last_clip)).is_not_empty()
	assert_str(intake._log.get_parsed_text()).contains("Void NPC struck")


func _wait_for_playback(preview: Node3D) -> void:
	for frame in 120:
		await get_tree().physics_frame
		if not preview._playing:
			return


func _weapon_index(picker: OptionButton, id: StringName) -> int:
	for index in picker.item_count:
		var item := picker.get_item_metadata(index) as WeaponData
		if item != null and item.id == id:
			return index
	return -1
