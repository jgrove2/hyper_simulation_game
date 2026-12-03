class_name ChatBubble
extends Control
## A hand-drawn speech bubble that floats over a point in the 3D world.
##
## Reusable: pickups use it for their "pickup" prompt and item menu; NPC
## dialogue and other prompts can use it the same way. It is screen-space UI
## (drawn over the scene, never through the pixel pipeline), so it stays
## crisp next to the live-pixelated characters.
##
## Look: a slightly wobbly black outline oval with a small tail at the bottom
## and a white fill, like a marker drawing. The bubble grows to fit its
## content and keeps the tail's tip on the anchor point.
##
## Usage:
##   var bubble := ChatBubble.new()
##   some_canvas_layer.add_child(bubble)
##   bubble.follow(npc, Vector3(0, 2.2, 0))
##   bubble.set_text("Hello!")          # or set_content(any_control)
##   bubble.popup()                      # dismiss() hides it again
##
## Put it in a CanvasLayer (or any canvas) of the viewport whose Camera3D
## looks at the anchor.

signal popped_up
signal dismissed

@export var outline_color: Color = Color.BLACK
@export var fill_color: Color = Color.WHITE
@export var text_color: Color = Color.BLACK
@export var font_size: int = 16
## Marker line width in pixels.
@export var line_width: float = 3.0
## Space between the content and the oval, in pixels.
@export var padding: Vector2 = Vector2(10, 6)
## Length of the tail below the oval, in pixels.
@export var tail_length: float = 12.0
## How far the outline strays from a perfect oval (share of the radius).
@export_range(0.0, 0.2, 0.005) var wobble: float = 0.03
## Seed for the wobble, so each bubble can look a little different.
@export var wobble_seed: float = 1.7
## Scale-and-fade-in time of [method popup], seconds. 0 = instant.
@export var pop_time: float = 0.1
## Added to the anchor's global position (world space, metres).
@export var world_offset: Vector3 = Vector3.ZERO

## The anchor followed each frame. When null, [member world_position] is used.
var target: Node3D
## Fixed anchor point, used while [member target] is null.
var world_position: Vector3 = Vector3.ZERO

var _content: VBoxContainer
var _outline := PackedVector2Array()
var _tail_tip := Vector2.ZERO
var _tween: Tween
var _laid_out_for := Vector2(-1, -1)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_theme_constant_override(&"separation", 2)
	add_child(_content)
	_content.minimum_size_changed.connect(_relayout)
	_relayout()


func _process(_delta: float) -> void:
	# Content can change size after it was added (fonts, theme, text edits).
	if _content.get_combined_minimum_size() != _laid_out_for:
		_relayout()
	if visible:
		update_screen_position()


## Anchors the tail to [param node] (plus [param offset], world space).
func follow(node: Node3D, offset: Vector3 = world_offset) -> void:
	target = node
	world_offset = offset
	update_screen_position()


## Anchors the tail to a fixed world point.
func anchor_at(point: Vector3) -> void:
	target = null
	world_position = point
	update_screen_position()


## World point the tail points at.
func get_anchor_world_position() -> Vector3:
	if is_instance_valid(target) and target.is_inside_tree():
		return target.global_position + world_offset
	return world_position + world_offset


## Replaces the content with one line of text.
func set_text(text: String) -> Label:
	clear_content()
	return add_text(text)


## Adds a line of text under the current content.
func add_text(text: String, size: int = font_size, color: Color = text_color) -> Label:
	var label := make_label(text, size, color)
	_content.add_child(label)
	_relayout()
	return label


## Replaces the content with [param control] (any Control: rows, lists...).
func set_content(control: Control) -> void:
	clear_content()
	add_content(control)


func add_content(control: Control) -> void:
	_content.add_child(control)
	_relayout()


func clear_content() -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_relayout()


## The container that holds the content, for callers that build rows.
func get_content() -> VBoxContainer:
	return _content


## Text of every Label in the content, joined by newlines (tests, debugging).
func get_text() -> String:
	var lines: Array[String] = []
	_collect_text(_content, lines)
	return "\n".join(lines)


## Shows the bubble with a small pop. Does nothing if already shown.
func popup() -> void:
	if visible:
		return
	visible = true
	update_screen_position()
	if _tween != null:
		_tween.kill()
	if pop_time > 0.0 and is_inside_tree():
		scale = Vector2(0.6, 0.6)
		modulate.a = 0.0
		_tween = create_tween().set_parallel()
		(
			_tween
			. tween_property(self, ^"scale", Vector2.ONE, pop_time)
			. set_trans(Tween.TRANS_BACK)
			. set_ease(Tween.EASE_OUT)
		)
		_tween.tween_property(self, ^"modulate:a", 1.0, pop_time)
	else:
		scale = Vector2.ONE
		modulate.a = 1.0
	popped_up.emit()


func dismiss() -> void:
	if not visible:
		return
	if _tween != null:
		_tween.kill()
		_tween = null
	scale = Vector2.ONE
	modulate.a = 1.0
	visible = false
	dismissed.emit()


func is_shown() -> bool:
	return visible


## Tail tip in the bubble's own coordinates.
func get_tail_tip() -> Vector2:
	return _tail_tip


## Moves the bubble so the tail tip sits on the anchor's screen position.
## Called every frame while shown. Parks it off screen when the anchor is
## behind the camera or there is no camera.
func update_screen_position() -> void:
	if not is_inside_tree():
		return
	var camera := get_viewport().get_camera_3d()
	var point := get_anchor_world_position()
	if camera == null or camera.is_position_behind(point):
		position = Vector2(-100000, -100000)
		return
	position = (camera.unproject_position(point) - _tail_tip).round()


## A label in the bubble's style.
func make_label(text: String, size: int = font_size, color: Color = text_color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_size_override(&"font_size", size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


## A small black key cap with a white letter ("F"), for button hints.
static func make_key_cap(key: String, size: int = 13) -> Control:
	var cap := PanelContainer.new()
	cap.name = "KeyCap"
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color.BLACK
	style.set_corner_radius_all(3)
	style.content_margin_left = 5
	style.content_margin_right = 5
	style.content_margin_top = 0
	style.content_margin_bottom = 1
	cap.add_theme_stylebox_override(&"panel", style)
	var label := Label.new()
	label.text = key
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override(&"font_color", Color.WHITE)
	label.add_theme_font_size_override(&"font_size", size)
	cap.add_child(label)
	return cap


func _draw() -> void:
	if _outline.size() < 3:
		return
	draw_colored_polygon(_outline, fill_color)
	var closed := _outline.duplicate()
	closed.append(_outline[0])
	draw_polyline(closed, outline_color, line_width, false)
	# Round the corners of the thick line so it reads as a marker stroke.
	var dot := line_width * 0.5
	for point in _outline:
		draw_circle(point, dot, outline_color, true, -1.0, false)


## Sizes the oval around the content and rebuilds the outline.
func _relayout() -> void:
	if _content == null:
		return
	var inner := _content.get_combined_minimum_size()
	_laid_out_for = inner
	var half := inner * 0.5 + padding
	# Big enough that the padded content box sits inside the oval.
	var radii := Vector2(maxf(half.x * 1.22, 18.0), maxf(half.y * 1.38, 12.0))
	var margin: Vector2 = Vector2.ONE * (line_width + 2.0) + radii * wobble
	var center: Vector2 = margin + radii
	_content.position = (center - inner * 0.5).round()
	_content.size = inner
	_outline = _build_outline(center, radii)
	size = Vector2(center.x * 2.0, _tail_tip.y + line_width).ceil()
	pivot_offset = _tail_tip
	queue_redraw()
	update_screen_position()


func _build_outline(center: Vector2, radii: Vector2) -> PackedVector2Array:
	var points := PackedVector2Array()
	# The tail leaves the oval a little left of the bottom, like the sketch.
	var tail_angle := PI * 0.5 + 0.18
	var tail_half := clampf(7.0 / radii.x, 0.06, 0.4)
	var steps := 56
	var start := tail_angle + tail_half
	var span := TAU - tail_half * 2.0
	for i in steps + 1:
		var angle := start + span * float(i) / float(steps)
		points.append(_oval_point(center, radii, angle))
	var base := _oval_point(center, radii, tail_angle)
	_tail_tip = (base + Vector2(-tail_length * 0.3, tail_length)).round()
	# Right side of the tail bends a little before the tip: a hand-drawn hook.
	var right := points[points.size() - 1]
	points.append(right.lerp(_tail_tip, 0.55) + Vector2(1.5, 0.0))
	points.append(_tail_tip)
	return points


func _oval_point(center: Vector2, radii: Vector2, angle: float) -> Vector2:
	var s := wobble_seed
	var wave := (
		sin(angle * 3.0 + s) + 0.6 * sin(angle * 5.0 + s * 2.3) + 0.4 * sin(angle * 2.0 + s * 3.1)
	)
	var r := 1.0 + wobble * wave * 0.5
	return center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y) * r


func _collect_text(node: Node, lines: Array[String]) -> void:
	for child in node.get_children():
		if child is Label and (child as Label).text != "":
			lines.append((child as Label).text)
		elif child is Control and child.get_child_count() > 0 and child is HBoxContainer:
			var parts: Array[String] = []
			for sub in child.get_children():
				_collect_inline(sub, parts)
			if not parts.is_empty():
				lines.append(" ".join(parts))
		else:
			_collect_text(child, lines)


func _collect_inline(node: Node, parts: Array[String]) -> void:
	if node is Label:
		if (node as Label).text != "":
			parts.append((node as Label).text)
		return
	for child in node.get_children():
		_collect_inline(child, parts)
