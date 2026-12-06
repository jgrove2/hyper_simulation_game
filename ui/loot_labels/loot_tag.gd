class_name LootTag
extends PanelContainer
## A small flat tag naming one ItemPickup on screen: an accent line in the
## item category's colour, its icon and its short name.
## LootLabels pools these over the items on the ground. PickupPrompt shows a
## brighter one with a key cap and "1/3" on the focused item.
## Screen-space and flat on purpose, so loot never reads as a ChatBubble.

const WEAPON_COLOR := Color(0.66, 0.8, 0.95)
const ARMOR_COLOR := Color(0.9, 0.74, 0.5)
const CONSUMABLE_COLOR := Color(0.95, 0.62, 0.6)
const OTHER_COLOR := Color(0.86, 0.86, 0.82)
const BACK_COLOR := Color(0.06, 0.06, 0.08, 0.72)
const FOCUS_BACK_COLOR := Color(0.1, 0.09, 0.06, 0.92)
const FOCUS_COLOR := Color(1.0, 0.86, 0.35)
## Names longer than this are cut short.
const MAX_NAME := 18
## Where a tag waits while its item is off screen.
const OFF_SCREEN := Vector2(-100000, -100000)

@export var font_size: int = 11:
	set(value):
		font_size = value
		for label: Label in [name_label, position_label]:
			if label != null:
				label.add_theme_font_size_override(&"font_size", font_size)
## Room for the icon, pixels. Model renders are scaled to fit it; pixel-art
## files show at a whole multiple of their own size that fits (at least 1),
## so every texel stays square and crisp.
@export var icon_size: int = 22

## The pickup shown now. Null = free (in the pool).
var pickup: ItemPickup
var key_cap: KeyCap
var icon_rect: TextureRect
var name_label: Label
var position_label: Label

var _style: StyleBoxFlat
var _shown_item: ItemData


static func category_color(item: ItemData) -> Color:
	if item is WeaponData:
		return WEAPON_COLOR
	if item is EquipmentData:
		return ARMOR_COLOR
	if item is ConsumableData:
		return CONSUMABLE_COLOR
	return OTHER_COLOR


static func short_name(item: ItemData) -> String:
	var text := item.display_name
	return text if text.length() <= MAX_NAME else text.left(MAX_NAME - 1).strip_edges() + "…"


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_style = StyleBoxFlat.new()
	_style.bg_color = BACK_COLOR
	_style.border_width_left = 2
	_style.set_corner_radius_all(2)
	_style.content_margin_left = 5
	_style.content_margin_right = 5
	_style.content_margin_top = 0
	_style.content_margin_bottom = 0
	add_theme_stylebox_override(&"panel", _style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 4)
	add_child(row)
	key_cap = KeyCap.new()
	key_cap.visible = false
	row.add_child(key_cap)
	icon_rect = TextureRect.new()
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Its own size, at a whole pixel: the row would stretch it otherwise.
	icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon_rect)
	name_label = _make_label(row)
	position_label = _make_label(row)
	position_label.add_theme_color_override(&"font_color", Color(0.75, 0.75, 0.72))


## Shows [param item_pickup]; null frees the tag.
func show_pickup(item_pickup: ItemPickup) -> void:
	if item_pickup != pickup:
		_shown_item = null
	pickup = item_pickup
	if pickup == null:
		visible = false
		return
	if pickup.item != _shown_item:
		_update_text()


## Turns this into the focused item's tag: brighter, with the key to press.
## [param place] is "1/3" when several items are in reach, else "".
func set_focus_style(key: String, place: String = "") -> void:
	key_cap.visible = true
	key_cap.set_key(key)
	_style.bg_color = FOCUS_BACK_COLOR
	_style.border_color = FOCUS_COLOR
	_style.set_border_width_all(1)
	position_label.text = place
	position_label.visible = place != ""


## Every visible word of the tag (tests).
func get_text() -> String:
	var parts: Array[String] = []
	if key_cap.visible:
		parts.append(key_cap.get_key())
	for label in [name_label, position_label]:
		if label.visible and label.text != "":
			parts.append(label.text)
	return " ".join(parts)


func _update_text() -> void:
	if pickup == null or pickup.item == null:
		return
	_shown_item = pickup.item
	var color := category_color(pickup.item)
	name_label.text = short_name(pickup.item)
	name_label.add_theme_color_override(&"font_color", color)
	position_label.visible = position_label.text != ""
	if not key_cap.visible:
		_style.border_color = color
	icon_rect.texture = ItemIcons.get_icon(pickup.item)
	icon_rect.visible = icon_rect.texture != null
	if ItemIcons.is_render(icon_rect.texture):
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		icon_rect.custom_minimum_size = Vector2(icon_size, icon_size)
	elif icon_rect.texture != null:
		icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var art := Vector2i(icon_rect.texture.get_size())
		var longest := maxi(maxi(art.x, art.y), 1)
		icon_rect.custom_minimum_size = art * maxi(icon_size / longest, 1)


func _make_label(row: Control) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	row.add_child(label)
	return label
