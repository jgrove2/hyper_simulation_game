extends GdUnitTestSuite
## LootLabels (when tags show, placement, hover) and the PickupFeed.

const PICKUP := preload("res://entities/pickups/item_pickup.tscn")
const PLAYER := preload("res://entities/characters/player/player.tres")
const POTION := preload("res://items/consumables/health_potion.tres")
const BREAD := preload("res://items/consumables/bread.tres")
const CAP := preload("res://items/equipment/leather_cap.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")

var _camera: Camera3D
var _player: VoidCreature
var _pickups: PickupComponent
var _labels: LootLabels
var _feed: PickupFeed


func before_test() -> void:
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.global_position = Vector3(0, 10, 14)
	_camera.look_at(Vector3.ZERO)
	_camera.make_current()
	_player = PLAYER.instantiate() as VoidCreature
	add_child(_player)
	_player.set_physics_process(false)
	_player.facing.face_towards(Vector3.RIGHT)
	_pickups = _player.get_node("PickupComponent") as PickupComponent
	_pickups.set_physics_process(false)
	_labels = _player.get_node("LootLabels") as LootLabels
	_labels.set_process(false)
	_feed = _player.get_node("PickupFeed") as PickupFeed
	_feed.set_process(false)


func after_test() -> void:
	_player.free()
	_camera.free()
	for node in get_tree().get_nodes_in_group(&"item_pickup"):
		node.free()


func _spawn(item: ItemData, pos: Vector3) -> ItemPickup:
	var pickup := PICKUP.instantiate() as ItemPickup
	pickup.item = item
	pickup.freeze = true
	add_child(pickup)
	pickup.set_physics_process(false)
	pickup.global_position = pos
	return pickup


## One step with show pickups held: the loot is revealed.
func _step() -> void:
	_player.controller.show_pickups_override = true
	_pickups.update()
	_labels.update()


func test_pixel_art_icons_are_crisp_and_at_a_whole_scale() -> void:
	var pickup := _spawn(CAP, Vector3(5.5, 0, 0))
	_step()
	var icon := _labels.get_tag(pickup).icon_rect
	assert_bool(ItemIcons.is_render(icon.texture)).is_false()
	assert_int(icon.texture_filter).is_equal(CanvasItem.TEXTURE_FILTER_NEAREST)
	var times := icon.custom_minimum_size / icon.texture.get_size()
	assert_vector(times).is_equal(times.round())
	assert_float(times.x).is_equal(times.y)
	assert_vector(icon.size).is_equal(icon.custom_minimum_size)


func test_model_icons_are_smooth_and_fit_the_tag() -> void:
	var pickup := _spawn(SWORD, Vector3(5.5, 0, 0))
	_step()
	var tag := _labels.get_tag(pickup)
	var icon := tag.icon_rect
	assert_bool(ItemIcons.is_render(icon.texture)).is_true()
	assert_int(icon.texture_filter).is_equal(CanvasItem.TEXTURE_FILTER_LINEAR)
	assert_vector(icon.custom_minimum_size).is_equal(Vector2.ONE * tag.icon_size)


func test_shows_items_near_the_player() -> void:
	var near := _spawn(POTION, Vector3(5.5, 0, 0))
	var far := _spawn(CAP, Vector3(-6.5, 0, 0))
	_step()
	assert_bool(_labels.is_tag_shown(near)).is_true()
	assert_bool(_labels.is_tag_shown(far)).is_false()
	assert_str(_labels.get_tag(near).get_text()).is_equal("Health Potion")
	_player.global_position = Vector3(-2, 0, 0)
	_step()
	assert_bool(_labels.is_tag_shown(near)).is_false()
	assert_bool(_labels.is_tag_shown(far)).is_true()


func test_tag_sits_over_its_item() -> void:
	var potion := _spawn(POTION, Vector3(3, 0, 1))
	_step()
	var tag := _labels.get_tag(potion)
	var expected := _camera.unproject_position(
		potion.global_position + Vector3.UP * _labels.anchor_height
	)
	assert_vector(tag.position + Vector2(tag.size.x * 0.5, tag.size.y)).is_equal_approx(
		expected, Vector2(1, 1)
	)


func test_only_holding_show_pickups_names_the_loot() -> void:
	var near := _spawn(POTION, Vector3(3, 0, 0))
	var settled := _spawn(CAP, Vector3(2.5, 0, 1))
	settled._settle()
	_pickups.update()
	_labels.update()
	assert_bool(_labels.is_tag_shown(near) or _labels.is_tag_shown(settled)).is_false()
	# Holding interact shows nothing.
	_player.controller.interact_override = true
	_player.controller.interact_held_override = true
	_pickups.update()
	_labels.update()
	assert_bool(_labels.is_tag_shown(near) or _labels.is_tag_shown(settled)).is_false()
	_step()
	assert_bool(_labels.is_tag_shown(near) and _labels.is_tag_shown(settled)).is_true()
	_pickups.cancel()
	assert_bool(_labels.is_tag_shown(near) or _labels.is_tag_shown(settled)).is_false()


func test_items_off_screen_or_behind_the_camera_have_no_tag() -> void:
	_labels.nearby_distance = 1000.0
	var off := _spawn(POTION, Vector3(-60, 0, 0))
	var behind := _spawn(POTION, Vector3(0, 0, 60))
	_step()
	assert_bool(_labels.is_tag_shown(off) or _labels.is_tag_shown(behind)).is_false()


func test_focused_item_has_the_prompt_instead() -> void:
	var potion := _spawn(POTION, Vector3(0.8, 0, 0))
	_step()
	assert_object(_pickups.focused).is_same(potion)
	assert_bool(_labels.is_tag_shown(potion)).is_false()


func test_tags_never_overlap() -> void:
	for i in 6:
		_spawn([POTION, BREAD, CAP][i % 3], Vector3(3.0 + i * 0.05, 0, 0))
	_step()
	var rects: Array[Rect2] = []
	for node in get_tree().get_nodes_in_group(&"item_pickup"):
		var tag := _labels.get_tag(node as ItemPickup)
		rects.append(Rect2(tag.position, tag.size))
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			assert_bool(rects[i].intersects(rects[j])).is_false()


func test_resolve_overlaps_pushes_the_upper_one_up() -> void:
	var rects: Array[Rect2] = [Rect2(0, 95, 40, 10), Rect2(5, 100, 40, 10), Rect2(200, 100, 40, 10)]
	var fixed: Array[Rect2] = [Rect2(0, 108, 40, 10)]
	var placed := LootLabels.resolve_overlaps(rects, fixed, 2.0)
	assert_float(placed[1].position.y).is_equal(96.0)
	assert_float(placed[0].position.y).is_equal(84.0)
	assert_vector(placed[2].position).is_equal(rects[2].position)


func test_tags_are_pooled() -> void:
	var potion := _spawn(POTION, Vector3(3, 0, 0))
	_step()
	var tag := _labels.get_tag(potion)
	potion.free()
	_step()
	var cap := _spawn(CAP, Vector3(3, 0, 0))
	_step()
	assert_object(_labels.get_tag(cap)).is_same(tag)
	assert_str(tag.get_text()).is_equal(CAP.display_name)


func test_tint_icon_and_short_name() -> void:
	assert_object(LootTag.category_color(SWORD)).is_equal(LootTag.WEAPON_COLOR)
	assert_object(LootTag.category_color(CAP)).is_equal(LootTag.ARMOR_COLOR)
	assert_object(LootTag.category_color(POTION)).is_equal(LootTag.CONSUMABLE_COLOR)
	var potion := _spawn(POTION, Vector3(3, 0, 0))
	_step()
	var tag := _labels.get_tag(potion)
	assert_str(tag.get_text()).is_equal("Health Potion")
	assert_object(tag.icon_rect.texture).is_same(ItemIcons.get_icon(POTION))
	var long := ItemData.new()
	long.display_name = "Extremely Long Item Name"
	assert_int(LootTag.short_name(long).length()).is_less_equal(LootTag.MAX_NAME)


func test_mouse_over_an_item_or_its_tag_focuses_it() -> void:
	var a := _spawn(POTION, Vector3(0.6, 0, 0))
	var b := _spawn(CAP, Vector3(-1.5, 0, 0))
	_step()
	assert_object(_pickups.focused).is_same(a)
	_labels.mouse_override = _camera.unproject_position(b.global_position)
	_step()
	assert_object(_pickups.focused).is_same(b)
	# Off it again, over the other one's tag.
	_step()
	var tag := _labels.get_tag(a)
	_labels.mouse_override = tag.position + tag.size * 0.5
	_step()
	assert_object(_pickups.focused).is_same(a)


# --- feed ------------------------------------------------------------------


func test_feed_stacks_repeats_and_fades() -> void:
	_pickups.picked_up.emit(POTION, 1)
	assert_array(_feed.get_lines()).contains_exactly(["+ Health Potion"])
	_feed.update(1.5)
	_pickups.picked_up.emit(POTION, 1)
	_pickups.picked_up.emit(BREAD, 3)
	assert_array(_feed.get_lines()).contains_exactly(["+ Health Potion x2", "+ Bread x3"])
	_feed.update(1.5)
	assert_int(_feed.get_lines().size()).is_equal(2)
	_feed.update(1.0)
	assert_array(_feed.get_lines()).is_empty()


func test_feed_keeps_to_its_line_limit() -> void:
	_feed.max_lines = 2
	for item: ItemData in [POTION, BREAD, CAP]:
		_feed.add_line(item, 1)
	assert_array(_feed.get_lines()).contains_exactly(["+ Bread", "+ " + CAP.display_name])


func test_feed_says_when_the_bag_is_full() -> void:
	_pickups.refused.emit(null)
	_pickups.refused.emit(null)
	assert_array(_feed.get_lines()).contains_exactly(["Bag full"])
	assert_float(PickupFeed.shake_offset(0.0)).is_not_equal(0.0)
	assert_float(PickupFeed.shake_offset(1.0)).is_equal(0.0)
	_feed.update(5.0)
	assert_array(_feed.get_lines()).is_empty()
