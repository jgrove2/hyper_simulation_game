class_name InventoryCell
extends PanelContainer
## One square of the inventory grid or one equipment slot: an item icon and
## a stack count. Click selects, double-click (or ui_accept) uses / equips,
## dragging moves the item to another cell, onto an equipment slot, or off
## the panel into the world. The screen does the actual moves: the
## InventoryScreen, or the ContainerScreen (two bags side by side), which sets
## [member source] so a drop knows which bag the item came from.

enum Kind { BAG, EQUIPMENT }

const SIZE := Vector2(48, 48)

var kind: Kind = Kind.BAG
## Bag cell index, or the EquipmentComponent.Slot for equipment slots.
var index: int = 0
## The screen that owns the cell (InventoryScreen or ContainerScreen). It
## answers select_cell, activate_cell, get_cell_item, can_drop and
## handle_drop.
var screen: Node
## The bag this cell shows, when a screen shows more than one. Optional.
var source: InventoryComponent

var _icon: TextureRect
var _count: Label
var _caption: Label
var _style: StyleBoxFlat


func _init() -> void:
	custom_minimum_size = SIZE
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_style = StyleBoxFlat.new()
	_style.bg_color = Color(0.12, 0.11, 0.15, 0.95)
	_style.border_color = Color(0.3, 0.28, 0.36)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(3)
	add_theme_stylebox_override(&"panel", _style)
	_caption = Label.new()
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override(&"font_size", 10)
	_caption.modulate = Color(1, 1, 1, 0.35)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption)
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)
	_count = Label.new()
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	# Labels shrink to the middle by default; fill so BOTTOM means the cell's.
	_count.size_flags_vertical = Control.SIZE_FILL
	_count.add_theme_font_size_override(&"font_size", 12)
	_count.add_theme_constant_override(&"outline_size", 4)
	_count.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_count)
	focus_entered.connect(
		func() -> void:
			if screen != null:
				screen.select_cell(self)
	)


## Shows [param item] (null = empty) with [param count] (shown when > 1).
## [param caption] is drawn faintly in an empty cell (slot names).
func show_item(item: ItemData, count: int = 1, caption: String = "") -> void:
	_icon.texture = ItemIcons.get_icon(item)
	_count.text = str(count) if item != null and count > 1 else ""
	_caption.text = caption if item == null else ""
	tooltip_text = "" if item == null else item.display_name


func get_icon_texture() -> Texture2D:
	return _icon.texture


func get_count_text() -> String:
	return _count.text


func set_selected(selected: bool) -> void:
	_style.border_color = Color(1.0, 0.85, 0.4) if selected else Color(0.3, 0.28, 0.36)


func get_payload() -> Dictionary:
	return {"inventory_drag": true, "kind": kind, "index": index, "source": source}


func _gui_input(event: InputEvent) -> void:
	if screen == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		screen.select_cell(self)
		if event.double_click:
			screen.activate_cell(self)
			accept_event()
	elif event.is_action_pressed(&"ui_accept"):
		screen.activate_cell(self)
		accept_event()


func _get_drag_data(_at_position: Vector2) -> Variant:
	if screen == null or screen.get_cell_item(self) == null:
		return null
	var preview := TextureRect.new()
	preview.texture = _icon.texture
	preview.texture_filter = _icon.texture_filter
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.size = SIZE
	preview.position = -SIZE * 0.5
	var holder := Control.new()
	holder.add_child(preview)
	set_drag_preview(holder)
	return get_payload()


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return screen != null and screen.can_drop(data, self)


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	screen.handle_drop(data, self)
