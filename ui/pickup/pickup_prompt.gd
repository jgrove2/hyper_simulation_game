class_name PickupPrompt
extends CanvasLayer
## Shows which item interact will take. The PickupComponent's focused item
## always has an outline while it is in reach. Only while show pickups is held
## (reveal mode) is there also a small LootTag over it, "[F] Health Potion"
## plus "1/3" when several are in reach. Esc cancels reveal mode; that press is
## consumed so the pause menu doesn't open. No other input is touched.

@export var pickups: PickupComponent
## Tag height above the item's centre, metres (world up).
@export var anchor_height: float = 0.3

var tag: LootTag

var _highlighted: ItemPickup


func _ready() -> void:
	layer = 2
	tag = LootTag.new()
	tag.name = "Tag"
	tag.font_size = 12
	add_child(tag)
	if pickups != null:
		pickups.nearby_changed.connect(func(_p: Array[ItemPickup]) -> void: refresh())
		pickups.focus_changed.connect(func(_p: ItemPickup) -> void: refresh())
		pickups.revealing_changed.connect(func(_on: bool) -> void: refresh())
	refresh()


func _process(_delta: float) -> void:
	if not is_shown() or not is_instance_valid(pickups.focused):
		return
	update_position()


func _input(event: InputEvent) -> void:
	if pickups == null or not pickups.revealing:
		return
	if event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel"):
		pickups.cancel()
		get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	_highlight(null)


## Rebuilds the tag and the outline from the PickupComponent's state.
func refresh() -> void:
	var focused: ItemPickup = null
	if pickups != null and is_instance_valid(pickups.focused):
		focused = pickups.focused
	_highlight(focused)
	if focused == null or not pickups.revealing:
		tag.show_pickup(null)
		return
	tag.show_pickup(focused)
	var total := pickups.nearby.size()
	tag.set_focus_style(
		KeyCap.label_for(pickups.action), "%d/%d" % [pickups.get_focus_number(), total] if total > 1 else ""
	)
	tag.visible = true
	update_position()


func is_shown() -> bool:
	return tag.visible


## Screen rectangle of the tag.
func get_tag_rect() -> Rect2:
	return Rect2(tag.position, tag.size)


## Puts the tag's bottom centre over the item.
func update_position() -> void:
	if not is_inside_tree():
		return
	tag.show_pickup(pickups.focused)
	tag.size = tag.get_combined_minimum_size()
	var anchor := LootLabels.item_anchor(
		get_viewport().get_camera_3d(), pickups.focused, anchor_height
	)
	tag.position = (anchor - Vector2(tag.size.x * 0.5, tag.size.y)).round()


func _highlight(pickup: ItemPickup) -> void:
	if _highlighted == pickup and is_instance_valid(pickup):
		return
	if is_instance_valid(_highlighted):
		_highlighted.set_highlighted(false)
	_highlighted = pickup
	if pickup != null:
		pickup.set_highlighted(true)
