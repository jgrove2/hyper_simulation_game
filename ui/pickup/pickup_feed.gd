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
## Oldest first: {item, count, age, label}. item is null for "Bag full".
var _lines: Array[Dictionary] = []


func _ready() -> void:
	layer = 2
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	margin.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	margin.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for side in ["right", "bottom"]:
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
	for line in _lines.duplicate():
		line.age += delta
		var left: float = show_time + fade_time - line.age
		if left <= 0.0:
			_remove(line)
		else:
			(line.label as Label).modulate.a = (
				clampf(left / fade_time, 0.0, 1.0) if fade_time > 0.0 else 1.0
			)
			if line.item == null:
				(line.label as Label).position.x = (
					_list.size.x - (line.label as Label).size.x + shake_offset(line.age)
				)


## The bag refused something.
func show_full() -> void:
	add_line(null, 1)


## Sideways shake of the "Bag full" line [param age] seconds in, pixels.
static func shake_offset(age: float) -> float:
	var left := 1.0 - age / SHAKE_TIME
	return roundf(sin(age * 60.0 + 1.0) * SHAKE_PIXELS * left) if left > 0.0 else 0.0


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
	var line := {item = item, count = count, age = 0.0, label = label}
	_lines.append(line)
	_write(line)
	while _lines.size() > maxi(max_lines, 1):
		_remove(_lines[0])


## The lines shown, oldest first.
func get_lines() -> Array[String]:
	var texts: Array[String] = []
	for line in _lines:
		texts.append((line.label as Label).text)
	return texts


func _write(line: Dictionary) -> void:
	(line.label as Label).modulate.a = 1.0
	if line.item == null:
		(line.label as Label).text = "Bag full"
		return
	var text: String = "+ " + (line.item as ItemData).display_name
	(line.label as Label).text = text if line.count <= 1 else "%s x%d" % [text, line.count]


func _remove(line: Dictionary) -> void:
	# erase() compares dictionaries by value; these differ in their label.
	_lines.erase(line)
	_list.remove_child(line.label)
	(line.label as Label).queue_free()
