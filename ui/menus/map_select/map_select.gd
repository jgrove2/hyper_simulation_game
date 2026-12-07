class_name MapSelect
extends Control
## Lists every map in [member catalog] as a button, plus Back.
## Emits map_selected(map) / back_pressed; SceneRouter acts on them when
## [member use_router] is on. ui_cancel also goes back.

signal map_selected(map: MapData)
signal back_pressed

@export var catalog: MapCatalog
@export var use_router: bool = true

@onready var map_list: VBoxContainer = %MapList
@onready var back_button: Button = %BackButton


func _ready() -> void:
	back_button.pressed.connect(back_pressed.emit)
	if use_router:
		map_selected.connect(SceneRouter.goto_map)
		back_pressed.connect(SceneRouter.goto_character_customization)
	_build_list()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		back_pressed.emit()


func get_map_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for child in map_list.get_children():
		if child is Button:
			buttons.append(child)
	return buttons


func _build_list() -> void:
	for child in map_list.get_children():
		child.free()
	if catalog == null:
		return
	for map in catalog.maps:
		if map == null:
			continue
		var button := Button.new()
		button.name = "%sButton" % String(map.id).to_pascal_case()
		button.text = map.display_name
		button.tooltip_text = map.description
		button.custom_minimum_size = Vector2(0, 48)
		button.pressed.connect(map_selected.emit.bind(map))
		map_list.add_child(button)
	var buttons := get_map_buttons()
	var first: Control = buttons[0] if not buttons.is_empty() else back_button
	first.grab_focus.call_deferred()
