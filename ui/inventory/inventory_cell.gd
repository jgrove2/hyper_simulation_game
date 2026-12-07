class_name InventoryCell
extends PanelContainer
## One square of a bag grid or one equipment slot: an item icon and a stack
## count. It knows nothing of the screen it is in: a click (or focus) asks
## for it to be selected through [signal select_requested], a double-click or
## ui_accept emits [signal activated], and dragging it hands over an
## InventoryDragData. The screen decides what a drop onto it does by
## forwarding drops with [method Control.set_drag_forwarding].

signal select_requested(cell: InventoryCell)
signal activated(cell: InventoryCell)

enum Kind { BAG, EQUIPMENT }

const SIZE := Vector2(48, 48)

var kind: Kind = Kind.BAG
## Bag cell index, or the EquipmentComponent.Slot for equipment slots.
var index: int = 0
## The bag this cell shows. Null for equipment slots.
var source: InventoryComponent
## The item shown, or null.
var item: ItemData
## A reserved equipment slot may display an icon but cannot be used.
var locked: bool = false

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
	focus_entered.connect(func() -> void: select_requested.emit(self))


func _gui_input(event: InputEvent) -> void:
	if locked:
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		select_requested.emit(self)
		if click.double_click:
			activated.emit(self)
			accept_event()
	elif event.is_action_pressed(&"ui_accept"):
		activated.emit(self)
		accept_event()


func _get_drag_data(_at_position: Vector2) -> Variant:
	if locked or item == null:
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


## Shows [param item] (null = empty) with [param count] (shown when > 1).
## [param caption] is drawn faintly in an empty cell (slot names).
func show_item(shown: ItemData, count: int = 1, caption: String = "") -> void:
	item = shown
	_icon.texture = ItemIcons.get_icon(item)
	# Model renders are full resolution; only pixel-art files stay crisp.
	_icon.texture_filter = (
		CanvasItem.TEXTURE_FILTER_LINEAR
		if ItemIcons.is_render(_icon.texture)
		else CanvasItem.TEXTURE_FILTER_NEAREST
	)
	_count.text = str(count) if item != null and count > 1 else ""
	_caption.text = caption if item == null else ""
	tooltip_text = "" if item == null else item.display_name


func get_icon_texture() -> Texture2D:
	return _icon.texture


func get_count_text() -> String:
	return _count.text


func set_locked(value: bool) -> void:
	locked = value
	focus_mode = Control.FOCUS_NONE if locked else Control.FOCUS_ALL
	_style.bg_color = Color(0.12, 0.12, 0.13, 0.95) if locked else Color(0.12, 0.11, 0.15, 0.95)
	_icon.modulate = Color(0.82, 0.82, 0.82, 0.76) if locked else Color.WHITE
	if locked:
		set_selected(false)
		tooltip_text = "%s occupies both hands" % item.display_name if item != null else ""


func set_selected(selected: bool) -> void:
	if locked:
		_style.border_color = Color(0.27, 0.27, 0.28)
	else:
		_style.border_color = Color(1.0, 0.85, 0.4) if selected else Color(0.3, 0.28, 0.36)


## What dragging this cell hands over.
func get_payload() -> InventoryDragData:
	return null if locked else InventoryDragData.new(kind, index, source)
