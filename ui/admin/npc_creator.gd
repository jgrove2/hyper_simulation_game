extends Control
## Main-menu authoring screen for humanoid CharacterData resources.

const NPC_BODY := preload("res://entities/characters/void_npc/void_npc_body.tres")
const NPC_SCENE := preload("res://entities/characters/void_npc/void_npc.tscn")
const ITEM_FOLDERS := ["shields", "equipment", "consumables"]

@onready var _editor: CharacterCustomization = %Appearance
@onready var _library: OptionButton = %Library
@onready var _display_name: LineEdit = %DisplayName
@onready var _named: CheckButton = %Named
@onready var _behavior: OptionButton = %Behavior
@onready var _drops_loot: CheckButton = %DropsLoot
@onready var _drawn: CheckButton = %Drawn
@onready var _status: Label = %Status
@onready var _confirm: ConfirmationDialog = %Discard
@onready var _export: FileDialog = %ExportDialog

var _items: Array[ItemData] = []
var _slots: Dictionary[int, OptionButton] = {}
var _draft: CharacterData
var _path: String
var _dirty: bool
var _pending_action: Callable


func _ready() -> void:
	_items = _load_items()
	_behavior.add_item("Combat AI", CharacterData.Brain.AI)
	_behavior.add_item("Stationary", CharacterData.Brain.NONE)
	_build_equipment()
	_library.item_selected.connect(_open_saved)
	%New.pressed.connect(func() -> void: _discard_or(_new))
	%Duplicate.pressed.connect(_duplicate)
	%Save.pressed.connect(_save)
	%Export.pressed.connect(_choose_export_path)
	%Test.pressed.connect(_test_in_zoo)
	%Back.pressed.connect(_back)
	%AddBag.pressed.connect(_add_bag_entry)
	%AddPool.pressed.connect(_add_pool_entry)
	%AddBag.disabled = _items.is_empty()
	%AddPool.disabled = _items.is_empty()
	_display_name.text_changed.connect(func(_value: String) -> void: _changed())
	_named.toggled.connect(func(value: bool) -> void:
		_draft.unique = value
		_changed()
	)
	_behavior.item_selected.connect(func(index: int) -> void:
		_draft.brain = _behavior.get_item_id(index) as CharacterData.Brain
		_changed()
	)
	_drops_loot.toggled.connect(func(value: bool) -> void:
		_draft.drops_loot = value
		_changed()
	)
	_drawn.toggled.connect(func(value: bool) -> void:
		_draft.loadout.start_drawn = value
		_gear_changed()
	)
	_editor.look_changed.connect(_look_changed)
	_confirm.confirmed.connect(func() -> void: _pending_action.call())
	_export.file_selected.connect(_export_profile)
	if SceneRouter.npc_test_draft != null:
		_edit(SceneRouter.npc_test_draft, SceneRouter.npc_test_library_path)
		_dirty = SceneRouter.npc_test_dirty
		SceneRouter.npc_test_draft = null
		SceneRouter.npc_test_library_path = ""
		SceneRouter.npc_test_dirty = false
		_status.text = "Returned from Game Zoo."
	else:
		_new()
	_display_name.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _new() -> void:
	var profile := CharacterData.new()
	profile.body = NPC_BODY
	profile.scene = NPC_SCENE
	profile.loadout = Loadout.new()
	_edit(profile, "")


func _edit(profile: CharacterData, path: String) -> void:
	_draft = profile
	_path = path
	_display_name.text = profile.display_name
	_named.set_pressed_no_signal(profile.unique)
	_drops_loot.set_pressed_no_signal(profile.drops_loot)
	_behavior.select(_behavior.get_item_index(profile.brain))
	_drawn.set_pressed_no_signal(profile.loadout.start_drawn)
	_editor.base_body = profile.body as VoidData
	_editor.edit(profile.look)
	for slot: int in _slots:
		_select_item(_slots[slot], null)
	for item in profile.loadout.equipped:
		var slot := EquipmentComponent.slot_for(item)
		if _slots.has(slot):
			_select_item(_slots[slot], item)
	if profile.loadout.main_hand_weapon_id != &"":
		var id := profile.loadout.main_hand_weapon_id
		_select_item(_slots[EquipmentComponent.Slot.MAIN_HAND], WeaponCatalog.find(id), id)
	_update_off_hand()
	_refresh_inventory_rows()
	_refresh_library()
	_dirty = false
	_changed_status()


func _open_saved(index: int) -> void:
	var path: String = _library.get_item_metadata(index)
	# Keep the current selection until the draft is closed.
	for current in _library.item_count:
		if _library.get_item_metadata(current) == _path:
			_library.select(current)
			break
	if path == _path:
		return
	_discard_or(func() -> void:
		var profile := NpcLibrary.load_saved_profile(path)
		if profile == null:
			_status.text = "Could not open NPC definition."
			return
		_edit(profile, path)
	)


func _duplicate() -> void:
	# Duplicates begin as unsaved drafts. The current draft is already an
	# independent copy of the loaded file, so there is no saved asset to mutate.
	_path = ""
	var name_text := _display_name.text.strip_edges()
	if not name_text.is_empty():
		_display_name.text = (name_text.left(59) + " Copy")
	_refresh_library()
	_changed()


func _back() -> void:
	_discard_or(SceneRouter.goto_admin_tools)


func _discard_or(action: Callable) -> void:
	if not _dirty:
		action.call()
		return
	_pending_action = action
	_confirm.popup_centered()


func _look_changed() -> void:
	_editor.preview.show_loadout(_draft.loadout)
	_changed()


func _gear_changed() -> void:
	_draft.loadout.equipped.clear()
	_draft.loadout.main_hand_weapon_id = &""
	_update_off_hand()
	for slot: int in _slots:
		var picker := _slots[slot]
		var item := _selected_item(picker)
		if slot == EquipmentComponent.Slot.MAIN_HAND:
			var selected: Variant = picker.get_selected_metadata()
			if item is WeaponData:
				_draft.loadout.main_hand_weapon_id = item.id
			elif selected is StringName:
				_draft.loadout.main_hand_weapon_id = selected
		elif item != null:
			_draft.loadout.equipped.append(item)
	_editor.preview.show_loadout(_draft.loadout)
	_changed()


func _update_off_hand() -> void:
	var weapon := _selected_item(_slots[EquipmentComponent.Slot.MAIN_HAND]) as WeaponData
	var off_hand := _slots[EquipmentComponent.Slot.OFF_HAND]
	off_hand.disabled = weapon != null and weapon.two_handed
	if off_hand.disabled:
		off_hand.select(0)
		off_hand.tooltip_text = "The selected weapon requires both hands."
	else:
		off_hand.tooltip_text = ""


func _changed() -> void:
	_dirty = true
	_changed_status()


func _changed_status() -> void:
	if _dirty:
		_status.text = "Unsaved changes"
	elif _path.is_empty():
		_status.text = "New NPC"
	else:
		_status.text = "Saved to NPC library"


func _snapshot() -> bool:
	_draft.display_name = _display_name.text.strip_edges()
	if _draft.display_name.is_empty():
		_status.text = "Enter an NPC name."
		_display_name.grab_focus()
		return false
	_draft.look = _editor.get_look()
	return true


func _save() -> void:
	if not _snapshot():
		return
	var directory_error := DirAccess.make_dir_recursive_absolute(NpcLibrary.SAVE_DIRECTORY)
	if directory_error != OK:
		_status.text = "Could not create NPC library (%s)." % error_string(directory_error)
		return
	var target := _path
	if target.is_empty():
		target = NpcLibrary.SAVE_DIRECTORY.path_join(
			Crypto.new().generate_random_bytes(16).hex_encode() + ".tres"
		)
	var temporary := target + ".pending.tres"
	var result := ResourceSaver.save(_draft, temporary)
	if result == OK:
		result = DirAccess.rename_absolute(temporary, target)
		if result != OK:
			DirAccess.remove_absolute(temporary)
	if result != OK:
		_status.text = "Could not save NPC (%s)." % error_string(result)
		return
	_path = target
	_refresh_library()
	_dirty = false
	_changed_status()


func _choose_export_path() -> void:
	if _snapshot():
		_export.current_file = _draft.display_name.to_snake_case().validate_filename() + ".tres"
		_export.popup_centered_ratio(0.75)


func _export_profile(path: String) -> void:
	if path.get_extension().to_lower() != "tres":
		_status.text = "Export requires a .tres file."
		return
	var result := ResourceSaver.save(_draft, path)
	_status.text = "Exported to " + path if result == OK else "Export failed (%s)." % error_string(result)


func _test_in_zoo() -> void:
	if _snapshot():
		SceneRouter.test_npc(_draft, _path, _dirty)


func _refresh_library() -> void:
	_library.clear()
	_library.add_item("Saved NPCs")
	_library.set_item_disabled(0, true)
	_library.set_item_metadata(0, "")
	var selected := 0
	var profiles := NpcLibrary.saved_profiles()
	for path in profiles:
		var profile := profiles[path]
		_library.add_item(profile.display_name + (" · Named" if profile.unique else " · Generic"))
		var index := _library.item_count - 1
		_library.set_item_metadata(index, path)
		if path == _path:
			selected = index
	_library.select(selected)


func _load_items() -> Array[ItemData]:
	var items: Array[ItemData] = []
	items.append_array(WeaponCatalog.all())
	for folder in ITEM_FOLDERS:
		var path: String = "res://items".path_join(folder)
		for file in ResourceLoader.list_directory(path):
			if file.get_extension() != "tres":
				continue
			var item := ResourceLoader.load(path.path_join(file)) as ItemData
			if item != null:
				items.append(item)
	items.sort_custom(func(a: ItemData, b: ItemData) -> bool:
		return a.display_name.naturalnocasecmp_to(b.display_name) < 0
	)
	return items


func _build_equipment() -> void:
	for slot: int in EquipmentComponent.Slot.values():
		var label := Label.new()
		label.text = EquipmentComponent.slot_name(slot)
		%Slots.add_child(label)
		var picker := _item_picker(slot)
		picker.item_selected.connect(func(_index: int) -> void: _gear_changed())
		%Slots.add_child(picker)
		_slots[slot] = picker


func _item_picker(slot: int = -1) -> OptionButton:
	var picker := OptionButton.new()
	picker.custom_minimum_size.x = 120
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.fit_to_longest_item = false
	if slot >= 0:
		picker.add_item("Empty")
		picker.set_item_metadata(0, null)
	for item in _items:
		if slot < 0 or EquipmentComponent.slot_for(item) == slot:
			picker.add_item(item.display_name)
			picker.set_item_metadata(picker.item_count - 1, item)
	return picker


func _selected_item(picker: OptionButton) -> ItemData:
	return picker.get_selected_metadata() as ItemData if picker.selected >= 0 else null


func _select_item(picker: OptionButton, item: ItemData, missing_id: StringName = &"") -> void:
	for index in range(picker.item_count - 1, -1, -1):
		if picker.get_item_metadata(index) is StringName:
			picker.remove_item(index)
	if item is WeaponData:
		missing_id = item.id
		if missing_id != &"":
			item = WeaponCatalog.find(missing_id)
	if item == null and missing_id != &"":
		var index := picker.item_count
		picker.add_item("Unpublished · " + String(missing_id))
		picker.set_item_metadata(index, missing_id)
		picker.set_item_disabled(index, true)
		picker.select(index)
		return
	for index in picker.item_count:
		if picker.get_item_metadata(index) == item:
			picker.select(index)
			return


func _add_bag_entry() -> void:
	var entry := LoadoutEntry.new()
	entry.assign_item(_items[0])
	_draft.loadout.bag.append(entry)
	_inventory_row(%BagRows, entry)
	_changed()


func _add_pool_entry() -> void:
	var entry := LootPoolEntry.new()
	entry.assign_item(_items[0])
	entry.chance = 0.25
	_draft.loadout.loot_pool.append(entry)
	_inventory_row(%PoolRows, entry)
	_changed()


func _refresh_inventory_rows() -> void:
	for list: VBoxContainer in [%BagRows, %PoolRows]:
		for row in list.get_children():
			list.remove_child(row)
			row.queue_free()
	for entry in _draft.loadout.bag:
		_inventory_row(%BagRows, entry)
	for entry in _draft.loadout.loot_pool:
		_inventory_row(%PoolRows, entry)


func _inventory_row(list: VBoxContainer, entry: LoadoutEntry) -> void:
	var row := HBoxContainer.new()
	var picker := _item_picker()
	_select_item(picker, entry.resolve_item(), entry.weapon_id if entry.weapon_id != &"" else (
		entry.item.id if entry.item is WeaponData else &""
	))
	picker.item_selected.connect(func(_index: int) -> void:
		entry.assign_item(_selected_item(picker))
		_changed()
	)
	row.add_child(picker)
	if entry is LootPoolEntry:
		_add_pool_fields(row, entry)
	else:
		var count := _number(row, "Quantity", 1, 999, entry.count)
		count.value_changed.connect(func(value: float) -> void:
			entry.count = int(value)
			_changed()
		)
	var remove := Button.new()
	remove.text = "Remove"
	remove.pressed.connect(func() -> void:
		if entry is LootPoolEntry:
			_draft.loadout.loot_pool.erase(entry)
		else:
			_draft.loadout.bag.erase(entry)
		row.queue_free()
		_changed()
	)
	row.add_child(remove)
	list.add_child(row)


func _add_pool_fields(row: HBoxContainer, entry: LootPoolEntry) -> void:
	var chance := _number(row, "Chance (%)", 0, 100, roundi(entry.chance * 100.0))
	chance.suffix = "%"
	var minimum := _number(row, "Minimum quantity", 1, 999, entry.count)
	var maximum := _number(row, "Maximum quantity", 1, 999, entry.max_count)
	chance.value_changed.connect(func(value: float) -> void:
		entry.chance = value / 100.0
		_changed()
	)
	minimum.value_changed.connect(func(value: float) -> void:
		entry.count = int(value)
		entry.max_count = maxi(entry.count, entry.max_count)
		maximum.set_value_no_signal(entry.max_count)
		_changed()
	)
	maximum.value_changed.connect(func(value: float) -> void:
		entry.max_count = int(value)
		entry.count = mini(entry.count, entry.max_count)
		minimum.set_value_no_signal(entry.count)
		_changed()
	)


func _number(row: HBoxContainer, hint: String, minimum: int, maximum: int, value: int) -> SpinBox:
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.value = value
	field.custom_minimum_size.x = 66
	field.tooltip_text = hint
	field.get_line_edit().tooltip_text = hint
	row.add_child(field)
	return field
