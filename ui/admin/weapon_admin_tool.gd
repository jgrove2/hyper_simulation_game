extends Control

const Profiles := preload("res://ui/admin/weapon_intake_profiles.gd")
const Preview := preload("res://ui/admin/weapon_intake_preview.gd")
const VOID_RACE: CharacterRace = preload("res://entities/characters/races/void.tres")
const MODEL_DIR := "res://assets/items/weapons"

@onready var _fields: VBoxContainer = %Fields
@onready var _playback: VBoxContainer = %Playback
@onready var _preview: Preview = %Preview
@onready var _status: Label = %Status
@onready var _model_dialog: FileDialog = %ModelDialog
@onready var _load_dialog: FileDialog = %LoadDialog
@onready var _icon_dialog: FileDialog = %IconDialog
@onready var _confirm: ConfirmationDialog = %Confirm

var _draft: WeaponData
var _loaded_path := ""
var _loaded_id: StringName
var _dirty := false
var _confirm_action: Callable
var _id: LineEdit
var _display_name: LineEdit
var _type: OptionButton
var _model_label: Label
var _icon_preview: TextureRect
var _icon_label: Label
var _use_model_icon: Button
var _stats: Dictionary[String, SpinBox] = {}
var _position: Array[SpinBox]
var _rotation: Array[SpinBox]
var _body: OptionButton
var _animations: ItemList
var _clips: Array[Dictionary] = []
var _play: Button
var _scrub: HSlider
var _time_label: Label
var _log: RichTextLabel


func _ready() -> void:
	_build_fields()
	_build_playback()
	%Back.pressed.connect(func() -> void: _confirm_discard(SceneRouter.goto_admin_tools))
	%New.pressed.connect(func() -> void: _confirm_discard(_new_weapon))
	%Load.pressed.connect(func() -> void: _confirm_discard(_choose_resource))
	%Save.pressed.connect(_save)
	%Publish.pressed.connect(_publish)
	%SpawnInZoo.pressed.connect(_spawn_in_zoo)
	%View.gui_input.connect(_preview.orbit)
	_model_dialog.file_selected.connect(_select_model)
	_icon_dialog.file_selected.connect(_select_icon)
	_load_dialog.file_selected.connect(_load_weapon)
	_confirm.confirmed.connect(func() -> void: _confirm_action.call())
	_preview.time_changed.connect(_update_time)
	_preview.playback_changed.connect(func(playing: bool) -> void:
		_play.text = "Pause" if playing else "Play"
	)
	_preview.hit_registered.connect(_log_hit)
	_preview.set_body(VOID_RACE.male)
	_new_weapon()
	if SceneRouter.weapon_test_id != &"":
		var path := WeaponCatalog.published_path(SceneRouter.weapon_test_id)
		SceneRouter.weapon_test_id = &""
		_load_weapon(path)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_confirm_discard(SceneRouter.goto_admin_tools)


func _build_fields() -> void:
	_heading(_fields, "Weapon")
	_id = _line_edit(_fields, "Weapon ID")
	_id.placeholder_text = "e.g. iron_glaive"
	_id.text_changed.connect(func(value: String) -> void:
		_draft.id = StringName(value.strip_edges())
		_dirty = true
		_update_spawn_button()
	)
	_display_name = _line_edit(_fields, "Display name")
	_display_name.text_changed.connect(func(value: String) -> void:
		_draft.display_name = value
		_dirty = true
	)
	_label(_fields, "Weapon type")
	_type = OptionButton.new()
	_fields.add_child(_type)
	for type in Profiles.TYPES:
		_type.add_item(Profiles.TYPES[type], type)
	_type.item_selected.connect(_change_type)
	_button(_fields, "Choose Model…", _choose_model)
	_model_label = _label(_fields, "")
	_model_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stat("model_scale", "Weapon scale", WeaponData.MIN_MODEL_SCALE, WeaponData.MAX_MODEL_SCALE, 0.001)
	_stats["model_scale"].allow_greater = false
	_stats["model_scale"].custom_arrow_step = 0.05
	_stats["model_scale"].suffix = "×"

	_heading(_fields, "Inventory icon")
	var icon_row := HBoxContainer.new()
	_fields.add_child(icon_row)
	_icon_preview = TextureRect.new()
	_icon_preview.custom_minimum_size = Vector2(56, 56)
	_icon_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_row.add_child(_icon_preview)
	var icon_controls := VBoxContainer.new()
	icon_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	icon_row.add_child(icon_controls)
	_button(icon_controls, "Choose Icon…", _choose_icon)
	_use_model_icon = _button(icon_controls, "Use Model Render", _clear_icon)
	_icon_label = _label(_fields, "")
	_icon_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	_heading(_fields, "Stats")
	_stat("base_damage", "Base damage", 0.0, 9999.0, 0.1)
	_stat("light_stamina_cost", "Stamina cost", 0.0, 9999.0, 0.1)
	_heading(_fields, "Grip")
	_position = _vector("Position (m)", "hand_position", 5.0, 0.001)
	_rotation = _vector("Rotation (°)", "hand_rotation_degrees", 360.0, 0.1)
	_stat("grip_offset", "Slide along handle (m)", -5.0, 5.0, 0.001)
	_stat("support_grip_offset", "Support hand offset (m)", -5.0, 5.0, 0.001)
	_heading(_fields, "Blade contact")
	_stat("blade_start", "Blade start (m)", -5.0, 5.0, 0.001)
	_stat("blade_end", "Blade end (0 uses mesh tip)", 0.0, 5.0, 0.001)


func _build_playback() -> void:
	_heading(_playback, "Character preview")
	var selectors := HBoxContainer.new()
	selectors.add_theme_constant_override(&"separation", 12)
	_playback.add_child(selectors)
	var race_column := VBoxContainer.new()
	race_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selectors.add_child(race_column)
	_label(race_column, "Race")
	var race := OptionButton.new()
	race.add_item(VOID_RACE.display_name)
	race.select(0)
	race_column.add_child(race)
	var body_column := VBoxContainer.new()
	body_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	selectors.add_child(body_column)
	_label(body_column, "Body")
	_body = OptionButton.new()
	_body.add_item("Male")
	_body.add_item("Female")
	_body.select(0)
	_body.item_selected.connect(func(index: int) -> void:
		_preview.set_body(VOID_RACE.male if index == 0 else VOID_RACE.female)
		var selected := _animations.get_selected_items()
		_refresh_animations(selected[0] if not selected.is_empty() else 0)
	)
	body_column.add_child(_body)
	_heading(_playback, "Animations")
	_animations = ItemList.new()
	_animations.custom_minimum_size.y = 94.0
	_animations.item_selected.connect(_select_clip)
	_playback.add_child(_animations)
	var buttons := HBoxContainer.new()
	_playback.add_child(buttons)
	_play = _button(buttons, "Play", _preview.play_pause)
	_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(buttons, "Reset", _preview.reset).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_label = _label(_playback, "")
	_scrub = HSlider.new()
	_scrub.step = 0.001
	_scrub.value_changed.connect(_preview.scrub)
	_playback.add_child(_scrub)
	var speed_label := _label(_playback, "Speed  1.00×")
	var speed_slider := HSlider.new()
	speed_slider.min_value = 0.1
	speed_slider.max_value = 1.5
	speed_slider.step = 0.05
	speed_slider.value = 1.0
	speed_slider.value_changed.connect(func(value: float) -> void:
		_preview.speed = value
		speed_label.text = "Speed  %.2f×" % value
	)
	_playback.add_child(speed_slider)
	var distance := _number(0.3, 3.5, 0.05)
	distance.value = Preview.TARGET_DISTANCE
	distance.value_changed.connect(_preview.set_target_distance)
	_label(_playback, "Void NPC distance (m)")
	_playback.add_child(distance)
	var show_hitboxes := CheckButton.new()
	show_hitboxes.text = "Show hitboxes"
	show_hitboxes.toggled.connect(_preview.show_hitboxes)
	_playback.add_child(show_hitboxes)
	_heading(_playback, "Combat event log")
	_log = RichTextLabel.new()
	_log.custom_minimum_size.y = 120.0
	_log.scroll_following = true
	_log.selection_enabled = true
	_playback.add_child(_log)
	_button(_playback, "Clear Log", _log.clear)


func _heading(parent: VBoxContainer, title: String) -> void:
	var label := _label(parent, title)
	label.add_theme_font_size_override(&"font_size", 19)
	label.add_theme_color_override(&"font_color", Color(0.69, 0.87, 0.9))


func _label(parent: Container, title: String) -> Label:
	var label := Label.new()
	label.text = title
	parent.add_child(label)
	return label


func _button(parent: Container, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _line_edit(parent: VBoxContainer, title: String) -> LineEdit:
	_label(parent, title)
	var field := LineEdit.new()
	parent.add_child(field)
	return field


func _number(minimum: float, maximum: float, step: float) -> SpinBox:
	var field := SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.step = step
	return field


func _stat(property: String, title: String, minimum: float, maximum: float, step: float) -> void:
	_label(_fields, title)
	var field := _number(minimum, maximum, step)
	field.allow_greater = true
	field.allow_lesser = minimum < 0.0
	field.value_changed.connect(func(value: float) -> void: _change_number(property, value))
	_fields.add_child(field)
	_stats[property] = field


func _vector(title: String, property: String, limit: float, step: float) -> Array[SpinBox]:
	_label(_fields, title)
	var row := HBoxContainer.new()
	_fields.add_child(row)
	var fields: Array[SpinBox] = []
	for axis in 3:
		var field := _number(-limit, limit, step)
		field.allow_greater = true
		field.allow_lesser = true
		field.get_line_edit().expand_to_text_length = false
		field.get_line_edit().custom_minimum_size.x = 46
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		field.prefix = ["X", "Y", "Z"][axis]
		field.value_changed.connect(func(value: float) -> void:
			var vector: Vector3 = _draft.get(property)
			vector[axis] = value
			_draft.set(property, vector)
			_dirty = true
			_preview.refresh_grip()
		)
		row.add_child(field)
		fields.append(field)
	return fields


func _change_number(property: String, value: float) -> void:
	_draft.set(property, value)
	_dirty = true
	if property != "base_damage" and property != "light_stamina_cost":
		_preview.refresh_grip()


func _new_weapon() -> void:
	var draft := WeaponData.new()
	draft.light_stamina_cost = 15.0
	Profiles.apply_type(draft, WeaponData.WeaponType.ONE_HANDED_SWORD)
	_set_draft(draft, "")


func _set_draft(data: WeaponData, path: String) -> void:
	_draft = data
	_loaded_path = path
	_loaded_id = data.id
	_dirty = false
	_id.text = data.id
	_display_name.text = data.display_name
	_type.select(_type.get_item_index(Profiles.resolved_type(data)))
	for property in _stats:
		_stats[property].set_value_no_signal(data.get(property))
	for axis in 3:
		_position[axis].set_value_no_signal(data.hand_position[axis])
		_rotation[axis].set_value_no_signal(data.hand_rotation_degrees[axis])
	_log.clear()
	_show_model()
	_refresh_animations()
	_update_spawn_button()
	if path.is_empty():
		_status.text = "New weapon draft"
	else:
		_status.text = ("Published · " if data.intake_published else "Loaded · ") + path


func _change_type(index: int) -> void:
	var type := _type.get_item_id(index) as WeaponData.WeaponType
	Profiles.apply_type(_draft, type)
	_stats["support_grip_offset"].set_value_no_signal(_draft.support_grip_offset)
	_refresh_animations()
	_dirty = true


func _choose_model() -> void:
	_model_dialog.current_dir = MODEL_DIR
	_model_dialog.popup_centered_ratio(0.75)


func _select_model(path: String) -> void:
	if not path.begins_with("res://assets/") or path.get_extension().to_lower() not in [
		"glb", "gltf", "tscn"
	]:
		_status.text = "Choose a GLB, glTF or 3D scene under res://assets/."
		return
	var model := ResourceLoader.load(path, "PackedScene") as PackedScene
	if model == null:
		_status.text = "Could not open model " + path
		return
	var instance := model.instantiate()
	var is_3d := instance is Node3D
	if instance != null:
		instance.free()
	if not is_3d:
		_status.text = "Choose a scene with a 3D root."
		return
	_draft.model_scene = model
	_dirty = true
	_show_model()
	_status.text = "Selected " + path.get_file()


func _show_model() -> void:
	var path := _draft.model_scene.resource_path if _draft.model_scene != null else ""
	_model_label.text = path.get_file() if not path.is_empty() else "No model selected"
	_model_label.tooltip_text = path
	_preview.set_weapon(_draft)
	_refresh_icon()


func _choose_icon() -> void:
	_icon_dialog.current_dir = ItemIcons.ICON_DIR
	_icon_dialog.popup_centered_ratio(0.75)


func _select_icon(path: String) -> void:
	if not path.begins_with("res://"):
		_status.text = "Choose an imported texture from this project."
		return
	var icon := ResourceLoader.load(path, "Texture2D") as Texture2D
	if icon == null:
		_status.text = "Choose an imported Texture2D."
		return
	_draft.icon = icon
	_dirty = true
	_refresh_icon()


func _clear_icon() -> void:
	_draft.icon = null
	_dirty = true
	_refresh_icon()


func _refresh_icon() -> void:
	_use_model_icon.disabled = _draft.icon == null
	_icon_preview.texture = ItemIcons.get_icon(_draft) if _draft.icon != null or _draft.model_scene != null else null
	_icon_label.text = "Model render" if _draft.icon == null else _draft.icon.resource_path.get_file()
	_icon_label.tooltip_text = _draft.icon.resource_path if _draft.icon != null else ""


func _choose_resource() -> void:
	_load_dialog.current_dir = WeaponCatalog.DIRECTORY
	_load_dialog.popup_centered_ratio(0.75)


func _load_weapon(path: String) -> void:
	var data := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as WeaponData
	if data == null:
		_status.text = "Choose a WeaponData .tres resource."
		return
	_set_draft(data, path)


func _save() -> void:
	if not _check_identity() or not _check_publication_conflict():
		return
	var path := WeaponCatalog.DRAFT_DIRECTORY.path_join(String(_draft.id) + ".tres")
	if FileAccess.file_exists(path) and _loaded_id != _draft.id:
		_status.text = "A draft with that ID exists. Load it or choose a different ID."
		return
	_write_weapon(path, false)


func _publish() -> void:
	if not _check_identity() or not _check_publication_conflict():
		return
	if _draft.model_scene == null:
		_status.text = "Choose a 3D model before publishing."
		return
	var problem := _preview.publication_error(_draft)
	if not problem.is_empty():
		_status.text = problem
		return
	_write_weapon(WeaponCatalog.published_path(_draft.id), true)


func _check_identity() -> bool:
	if not WeaponCatalog.valid_id(_draft.id):
		_status.text = "Enter an ID with lowercase letters, digits, underscores or hyphens. Fists is reserved."
		return false
	if _draft.display_name.strip_edges().is_empty():
		_status.text = "Enter a display name."
		return false
	return true


func _check_publication_conflict() -> bool:
	var target := WeaponCatalog.published_path(_draft.id)
	if not FileAccess.file_exists(target):
		return true
	var draft_path := WeaponCatalog.DRAFT_DIRECTORY.path_join(target.get_file())
	if _loaded_id == _draft.id and _loaded_path in [target, draft_path]:
		return true
	_status.text = "That ID is already in the catalog folder. Load the existing weapon to edit it."
	return false


func _write_weapon(path: String, published: bool) -> void:
	var snapshot := _draft.duplicate() as WeaponData
	snapshot.intake_published = published
	if published:
		snapshot.weapon_type = Profiles.resolved_type(_draft)
	var result := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if result == OK:
		# Keep an existing resource intact if serialization fails.
		# ResourceSaver needs a recognized extension, so use a hidden sibling.
		var token := Crypto.new().generate_random_bytes(8).hex_encode()
		var temporary := path.get_base_dir().path_join("." + token + ".pending.tres")
		var uid := ResourceLoader.get_resource_uid(path) if FileAccess.file_exists(path) else ResourceUID.INVALID_ID
		result = ResourceSaver.save(snapshot, temporary)
		if result == OK and uid != ResourceUID.INVALID_ID:
			result = ResourceSaver.set_uid(temporary, uid)
		if result == OK:
			result = DirAccess.rename_absolute(temporary, path)
		if FileAccess.file_exists(temporary):
			DirAccess.remove_absolute(temporary)
	if result != OK:
		_status.text = "Could not save weapon (%s). Run from a writable project checkout." % error_string(result)
		return
	if published:
		# Read fresh defaults as well as values written to the file. In-place
		# cache replacement can retain an optional icon omitted from the .tres.
		var saved := ResourceLoader.load(path, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
		if saved != null:
			saved.resource_path = ""
			saved.take_over_path(path)
		_draft.weapon_type = snapshot.weapon_type
	_draft.intake_published = published
	_loaded_path = path
	_loaded_id = _draft.id
	_dirty = false
	_status.text = ("Published " if published else "Saved draft ") + path
	_update_spawn_button()


func _update_spawn_button() -> void:
	%SpawnInZoo.disabled = WeaponCatalog.find(_draft.id) == null


func _spawn_in_zoo() -> void:
	if WeaponCatalog.find(_draft.id) != null:
		_confirm_discard(func() -> void: SceneRouter.test_weapon(_draft.id))


func _confirm_discard(action: Callable) -> void:
	if not _dirty:
		action.call()
		return
	_confirm_action = action
	_confirm.dialog_text = "Discard unsaved weapon changes?"
	_confirm.ok_button_text = "Discard"
	_confirm.popup_centered()


func _refresh_animations(selection: int = 0) -> void:
	_animations.clear()
	_clips.clear()
	var idle := _draft.armed_idle_clip
	if _preview.find_clip(idle).is_empty():
		idle = &"idle"
	_add_clip("Idle", idle)
	_add_clip("Draw", _draft.draw_clip)
	_add_clip("Sheathe release", _draft.sheathe_release_clip)
	_add_clip("Guard", _draft.parry_clip)
	for index in _draft.light_attacks.size():
		_add_attack("Light %d" % (index + 1), _draft.light_attacks[index])
	_add_attack("Heavy", _draft.heavy_attack, true)
	_add_attack("Heavy (alternate)", _draft.heavy_attack_alt, true)
	for index in _draft.dual_wield_light_attacks.size():
		_add_attack("Dual wield light %d" % (index + 1), _draft.dual_wield_light_attacks[index])
	_add_attack("Dual wield heavy", _draft.dual_wield_heavy_attack, true)
	if not _clips.is_empty():
		selection = clampi(selection, 0, _clips.size() - 1)
		_animations.select(selection)
		_select_clip(selection)


func _add_attack(label: String, attack: AttackAnimation, heavy: bool = false) -> void:
	if attack != null:
		_add_clip(label, attack.clip, attack, heavy)


func _add_clip(label: String, clip: StringName, attack: AttackAnimation = null, heavy: bool = false) -> void:
	var path: StringName = _preview.find_clip(clip)
	if path.is_empty():
		return
	_animations.add_item("%s · %s" % [label, clip])
	_animations.set_item_tooltip(_animations.item_count - 1, String(clip))
	_clips.append({"path": path, "attack": attack, "heavy": heavy})


func _select_clip(index: int) -> void:
	var clip := _clips[index]
	_preview.select_clip(clip.path, clip.attack, clip.heavy)
	_scrub.max_value = _preview.length
	_update_time(0.0)


func _update_time(seconds: float) -> void:
	_scrub.set_value_no_signal(seconds)
	_time_label.text = "Time  %.3f / %.3f s" % [seconds, _preview.length]


func _log_hit(seconds: float, damage: float) -> void:
	if _log.get_parsed_text().length() > 12000:
		_log.clear()
	_log.add_text("[Hit Registered] Void NPC struck at %.3f s · %.1f damage\n" % [seconds, damage])
