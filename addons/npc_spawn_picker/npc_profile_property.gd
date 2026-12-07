@tool
extends EditorProperty

const PROJECT_PROFILES := "res://entities/characters/void_npc/configs"

var _picker := OptionButton.new()
var _default_label: String


func _init(for_spawner: bool) -> void:
	_default_label = "None" if for_spawner else "Default character"
	_picker.fit_to_longest_item = false
	_picker.item_selected.connect(_select_profile)
	_picker.get_popup().about_to_popup.connect(_update_property)
	add_child(_picker)
	add_focusable(_picker)


func _update_property() -> void:
	var current := get_edited_object().get(get_edited_property()) as CharacterData
	var profiles := NpcLibrary.saved_profiles()
	for file in ResourceLoader.list_directory(PROJECT_PROFILES):
		if file.get_extension() not in ["res", "tres"]:
			continue
		var path := PROJECT_PROFILES.path_join(file)
		var profile := ResourceLoader.load(path) as CharacterData
		if profile != null and profile.brain != CharacterData.Brain.PLAYER:
			profiles[path] = profile
	var paths := profiles.keys()
	paths.sort_custom(func(a: String, b: String) -> bool:
		return _profile_label(profiles[a], a).naturalnocasecmp_to(_profile_label(profiles[b], b)) < 0
	)
	_picker.clear()
	_picker.add_item(_default_label)
	var selected := 0
	if current != null and not profiles.has(current.resource_path):
		_picker.add_item(_profile_label(current, current.resource_path) + " (assigned)")
		_picker.set_item_disabled(1, true)
		selected = 1
	for path in paths:
		var profile := profiles[path]
		_picker.add_item(_profile_label(profile, path))
		var index := _picker.item_count - 1
		_picker.set_item_metadata(index, path)
		_picker.get_popup().set_item_tooltip(index, path)
		if current != null and current.resource_path == path:
			selected = index
	_picker.select(selected)


func _set_read_only(read_only: bool) -> void:
	_picker.disabled = read_only


func _select_profile(index: int) -> void:
	if index == 0:
		emit_changed(get_edited_property(), null)
		return
	var path: String = _picker.get_item_metadata(index)
	var profile: CharacterData
	if path.begins_with("user://"):
		var saved := NpcLibrary.load_saved_profile(path)
		if saved != null:
			# Keep the selection portable when the level is checked into the project.
			profile = saved.duplicate(true) as CharacterData
	else:
		profile = ResourceLoader.load(path) as CharacterData
	if profile != null:
		emit_changed(get_edited_property(), profile)
	else:
		_update_property()


func _profile_label(profile: CharacterData, path: String) -> String:
	var title := profile.display_name
	if title.is_empty():
		title = profile.resource_name
	if title.is_empty():
		title = path.get_file().get_basename()
	if title.is_empty():
		title = "Unnamed NPC"
	return title + (" · Named" if profile.unique else " · Generic")
