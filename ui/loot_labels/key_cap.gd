class_name KeyCap
extends Control
## A tiny key cap ("F") for button hints in a LootTag.

const CAP_COLOR := Color(0.95, 0.93, 0.86)
const TEXT_COLOR := Color(0.08, 0.08, 0.1)

var _label: Label


## The label of the first key bound to [param action] ("F", "Tab"), or
## the action's name when no key is bound.
static func label_for(action: StringName) -> String:
	if InputMap.has_action(action):
		for event in InputMap.action_get_events(action):
			var key := event as InputEventKey
			if key != null:
				var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
				return OS.get_keycode_string(code)
	return String(action).capitalize()


func _init() -> void:
	name = "KeyCap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(20, 20)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override(&"font_size", 11)
	_label.add_theme_color_override(&"font_color", TEXT_COLOR)
	add_child(_label)


func _draw() -> void:
	var cap := Rect2(Vector2(3, 3), size - Vector2(6, 6))
	var style := StyleBoxFlat.new()
	style.bg_color = CAP_COLOR
	style.set_corner_radius_all(3)
	draw_style_box(style, cap)


func set_key(key: String) -> void:
	_label.text = key
	# Longer names ("Space") widen the cap.
	custom_minimum_size.x = maxf(20.0, 12.0 + 7.0 * key.length())


func get_key() -> String:
	return _label.text
