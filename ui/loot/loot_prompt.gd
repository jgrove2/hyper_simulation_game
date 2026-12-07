class_name LootPrompt
extends CanvasLayer
## "[F] Loot Void Soldier" over the container the LootComponent targets (a
## corpse, later a chest), so the player knows F opens it rather than picking
## up an item. "(empty)" once nothing is left in it. Styled like the focused
## LootTag. Reads no input.

@export var loot: LootComponent
## Tag height above the container's anchor (a corpse's hips), metres.
@export var anchor_height: float = 0.6

var panel: PanelContainer
var key_cap: KeyCap
var label: Label


func _ready() -> void:
	layer = 2
	panel = PanelContainer.new()
	panel.name = "Tag"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = LootTag.FOCUS_BACK_COLOR
	style.border_color = LootTag.FOCUS_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(2)
	style.content_margin_left = 5
	style.content_margin_right = 6
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	panel.add_theme_stylebox_override(&"panel", style)
	add_child(panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 5)
	panel.add_child(row)
	key_cap = KeyCap.new()
	row.add_child(key_cap)
	label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", 12)
	label.add_theme_color_override(&"font_color", LootTag.FOCUS_COLOR)
	row.add_child(label)
	if loot != null:
		loot.target_changed.connect(func(_t: LootableComponent) -> void: refresh())
	refresh()


func _process(_delta: float) -> void:
	if is_shown():
		refresh()


## Rebuilds the text and places the tag over the target.
func refresh() -> void:
	var target: LootableComponent = (
		loot.target if loot != null and is_instance_valid(loot.target) else null
	)
	panel.visible = target != null
	if target == null:
		return
	key_cap.set_key(KeyCap.label_for(loot.action))
	label.text = (
		"%s %s%s"
		% [target.verb, target.get_display_name(), " (empty)" if target.is_empty() else ""]
	)
	panel.size = panel.get_combined_minimum_size()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var point := target.get_world_position() + Vector3.UP * anchor_height
	if camera == null or camera.is_position_behind(point):
		panel.position = LootTag.OFF_SCREEN
		return
	var anchor := camera.unproject_position(point)
	panel.position = (anchor - Vector2(panel.size.x * 0.5, panel.size.y)).round()


func is_shown() -> bool:
	return panel != null and panel.visible


## Every visible word of the tag (tests).
func get_text() -> String:
	return "%s %s" % [key_cap.get_key(), label.text] if is_shown() else ""
