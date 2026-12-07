class_name CharacterCustomization
extends Control
## Route-independent appearance editor. The caller owns confirmation and navigation.

signal confirmed(look: CharacterLook)
signal canceled
signal look_changed

@export var races: Array[CharacterRace] = []
@export var base_body: VoidData
@export var initial_look: CharacterLook
## The parent owns headings, navigation and confirmation while embedded.
@export var embedded: bool = false
@export var confirm_text: String = "Confirm"

@onready var race_option: OptionButton = %RaceOption
@onready var body_option: OptionButton = %BodyOption
@onready var hair_option: OptionButton = %HairOption
@onready var facial_hair_option: OptionButton = %FacialHairOption
@onready var eye_color: ColorPickerButton = %EyeColor
@onready var preview: PlayerPreview = %Preview
@onready var confirm_button: Button = %ConfirmButton
@onready var back_button: Button = %BackButton

var _look: CharacterLook


func _ready() -> void:
	if embedded:
		$ScreenMargin/Screen/Title.hide()
		$ScreenMargin/Screen/Actions.hide()
		for side in ["left", "top", "right", "bottom"]:
			$ScreenMargin.add_theme_constant_override("margin_" + side, 0)
	confirm_button.text = confirm_text
	confirm_button.pressed.connect(func() -> void: confirmed.emit(_look.copy()))
	back_button.pressed.connect(canceled.emit)
	race_option.item_selected.connect(_select_race)
	body_option.item_selected.connect(_select_body)
	hair_option.item_selected.connect(_select_hair)
	facial_hair_option.item_selected.connect(_select_facial_hair)
	eye_color.color_changed.connect(_select_eye_color)
	%RotateLeft.pressed.connect(preview.turn.bind(-PI / 6.0))
	%RotateRight.pressed.connect(preview.turn.bind(PI / 6.0))
	%CloseUp.toggled.connect(_set_close_up)
	body_option.add_item("Male", CharacterLook.Body.MALE)
	body_option.add_item("Female", CharacterLook.Body.FEMALE)
	for race in races:
		race_option.add_item(race.display_name)
	if races.is_empty():
		for control in [race_option, body_option, hair_option, facial_hair_option, eye_color,
			confirm_button]:
			control.disabled = true
		return
	edit(initial_look)


## Replace the draft. Safe to call before adding the editor to the tree.
func edit(look: CharacterLook) -> void:
	if not is_node_ready():
		initial_look = look
		return
	if races.is_empty():
		return
	_look = look.copy() if look != null else CharacterLook.new()
	if look == null and base_body != null and base_body.appearance != null:
		_look.appearance = base_body.appearance.duplicate() as VoidAppearance
	if not races.has(_look.race):
		_look.race = races[0]
	race_option.select(races.find(_look.race))
	body_option.select(_look.body)
	eye_color.color = _look.appearance.eye_color
	_refresh_styles()
	_refresh_body()
	if not embedded:
		body_option.grab_focus.call_deferred()


func get_look() -> CharacterLook:
	return _look.copy()


func _unhandled_input(event: InputEvent) -> void:
	if not embedded and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		canceled.emit()


func _select_race(index: int) -> void:
	_look.race = races[index]
	_refresh_styles()
	_refresh_body()


func _select_body(index: int) -> void:
	_look.body = body_option.get_item_id(index) as CharacterLook.Body
	_refresh_body()


func _select_hair(index: int) -> void:
	_look.appearance.top_shape = _look.race.hair_styles[index - 1] if index > 0 else null
	preview.body.appearance = _look.appearance
	look_changed.emit()


func _select_facial_hair(index: int) -> void:
	_look.appearance.face_shape = _look.race.facial_hair_styles[index - 1] if index > 0 else null
	preview.body.appearance = _look.appearance
	look_changed.emit()


func _select_eye_color(color: Color) -> void:
	_look.appearance.eye_color = color
	preview.body.appearance = _look.appearance
	look_changed.emit()


func _refresh_body() -> void:
	preview.show_body(_look.make_body(base_body), _look.appearance)
	# Bring out facial details under the preview lighting.
	preview.body.visual.void_rim_width = 0.68
	preview.body.visual.void_rim_strength = 0.7
	_set_close_up(%CloseUp.button_pressed)
	look_changed.emit()


func _set_close_up(enabled: bool) -> void:
	var female := _look != null and _look.body == CharacterLook.Body.FEMALE
	var head_height := 1.33 if female else 1.41
	if enabled:
		preview.frame(0.68, head_height)
	else:
		preview.frame(1.95, 0.85)


func _refresh_styles() -> void:
	_look.appearance.top_shape = _populate_styles(
		hair_option, _look.race.hair_styles, _look.appearance.top_shape
	)
	_look.appearance.face_shape = _populate_styles(
		facial_hair_option, _look.race.facial_hair_styles, _look.appearance.face_shape
	)


func _populate_styles(
	option: OptionButton, styles: Array[VoidBodyShape], selected: VoidBodyShape
) -> VoidBodyShape:
	option.clear()
	option.add_item("None")
	var selected_index := 0
	for style in styles:
		option.add_item(style.display_name)
		if selected != null and style.id == selected.id:
			selected_index = option.item_count - 1
	option.select(selected_index)
	return styles[selected_index - 1] if selected_index > 0 else null
