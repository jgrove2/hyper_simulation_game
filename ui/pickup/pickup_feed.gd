class_name PickupFeed
extends CanvasLayer
## The pickup feed in the bottom-right corner: "+ Health Potion x2" for each
## thing taken. Taking more of the same adds to its line and keeps it up.
## When the bag has no room a red "Bag full" line shakes there instead.
## Lines fade [member show_time] seconds after their last change.

const FULL_COLOR := Color(1.0, 0.42, 0.35)
const SHAKE_TIME := 0.35
const SHAKE_PIXELS := 5.0

@export var pickups: PickupComponent
@export var show_time: float = 2.0
@export var fade_time: float = 0.4
## Lines shown at once; older ones drop off.
@export var max_lines: int = 6

var _list: VBoxContainer
## Oldest first.
var _lines: Array[FeedLine] = []


## Sideways shake of the "Bag full" line [param age] seconds in, pixels.
static func shake_offset(age: float) -> float:
	var left := 1.0 - age / SHAKE_TIME
	return roundf(sin(age * 60.0 + 1.0) * SHAKE_PIXELS * left) if left > 0.0 else 0.0


func _ready() -> void:
	layer = 2
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for side: String in ["right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	_list = VBoxContainer.new()
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_theme_constant_override(&"separation", 2)
	margin.add_child(_list)
	if pickups != null:
		pickups.picked_up.connect(add_line)
		pickups.refused.connect(func(_p: ItemPickup) -> void: show_full())


func _process(delta: float) -> void:
	update(delta)


func update(delta: float) -> void:
	for line: FeedLine in _lines.duplicate():
		line.age += delta
		var left := show_time + fade_time - line.age
		if left <= 0.0:
			_remove(line)
		else:
			line.label.modulate.a = clampf(left / fade_time, 0.0, 1.0) if fade_time > 0.0 else 1.0
			if line.item == null:
				line.label.position.x = _list.size.x - line.label.size.x + shake_offset(line.age)


## The bag refused something.
func show_full() -> void:
	add_line(null, 1)


## Reports [param count] of [param item] as taken.
func add_line(item: ItemData, count: int) -> void:
	for line in _lines:
		if line.item == item:
			line.count += count
			line.age = 0.0
			_write(line)
			return
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.add_theme_font_size_override(&"font_size", 14)
	label.add_theme_color_override(
		&"font_color", FULL_COLOR if item == null else LootTag.category_color(item)
	)
	label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override(&"outline_size", 4)
	_list.add_child(label)
	var line := FeedLine.new()
	line.item = item
	line.count = count
	line.label = label
	_lines.append(line)
	_write(line)
	while _lines.size() > maxi(max_lines, 1):
		_remove(_lines[0])


## The lines shown, oldest first.
func get_lines() -> Array[String]:
	var texts: Array[String] = []
	for line in _lines:
		texts.append(line.label.text)
	return texts


func _write(line: FeedLine) -> void:
	line.label.modulate.a = 1.0
	if line.item == null:
		line.label.text = "Bag full"
		return
	var text := "+ " + line.item.display_name
	line.label.text = text if line.count <= 1 else "%s x%d" % [text, line.count]


func _remove(line: FeedLine) -> void:
	_lines.erase(line)
	_list.remove_child(line.label)
	line.label.queue_free()


## One line of the feed.
class FeedLine:
	## Null for "Bag full".
	var item: ItemData
	var count: int = 1
	## Seconds since the line last changed.
	var age: float = 0.0
	var label: Label
