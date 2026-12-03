extends GdUnitTestSuite
## ChatBubble: content, sizing, following a 3D point, pop in / out.

var _camera: Camera3D
var _layer: CanvasLayer
var _bubble: ChatBubble


func before_test() -> void:
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.global_position = Vector3(0, 0, 10)
	_camera.make_current()
	_layer = CanvasLayer.new()
	add_child(_layer)
	_bubble = ChatBubble.new()
	_bubble.pop_time = 0.0
	_layer.add_child(_bubble)


func after_test() -> void:
	_layer.free()
	_camera.free()


func test_starts_hidden_and_pops_up() -> void:
	assert_bool(_bubble.is_shown()).is_false()
	var popped: Array = []
	_bubble.popped_up.connect(func() -> void: popped.append(true))
	_bubble.popup()
	_bubble.popup()
	assert_bool(_bubble.is_shown()).is_true()
	assert_int(popped.size()).is_equal(1)
	_bubble.dismiss()
	assert_bool(_bubble.is_shown()).is_false()


func test_text_and_custom_content() -> void:
	_bubble.set_text("Hello there")
	assert_str(_bubble.get_text()).is_equal("Hello there")
	var row := HBoxContainer.new()
	var key_cap := KeyCap.new()
	key_cap.set_key("F")
	row.add_child(key_cap)
	var label := Label.new()
	label.text = "pickup"
	row.add_child(label)
	_bubble.set_content(row)
	await get_tree().process_frame
	assert_str(_bubble.get_text()).is_equal("F pickup")
	_bubble.add_text("2 items")
	assert_str(_bubble.get_text()).is_equal("F pickup\n2 items")


func test_grows_with_content_and_keeps_content_inside() -> void:
	_bubble.set_text("Hi")
	await get_tree().process_frame
	var small := _bubble.size
	_bubble.set_text("A much longer line of chat bubble text")
	_bubble.add_text("and a second line")
	await get_tree().process_frame
	assert_float(_bubble.size.x).is_greater(small.x)
	assert_float(_bubble.size.y).is_greater(small.y)
	var content := _bubble.get_content()
	(
		assert_bool(
			Rect2(Vector2.ZERO, _bubble.size).encloses(Rect2(content.position, content.size))
		)
		. is_true()
	)


func test_tail_tip_is_at_the_bottom() -> void:
	_bubble.set_text("pickup")
	await get_tree().process_frame
	var tip := _bubble.get_tail_tip()
	assert_float(tip.y).is_equal_approx(_bubble.size.y - _bubble.line_width, 1.0)
	assert_float(tip.x).is_between(0.0, _bubble.size.x)


func test_tail_points_at_the_followed_node() -> void:
	var anchor := Node3D.new()
	add_child(anchor)
	anchor.global_position = Vector3(1, 0.5, 0)
	_bubble.set_text("pickup")
	_bubble.follow(anchor, Vector3(0, 0.5, 0))
	_bubble.popup()
	await get_tree().process_frame
	var expected := _camera.unproject_position(Vector3(1, 1, 0))
	assert_vector(_bubble.position + _bubble.get_tail_tip()).is_equal_approx(
		expected, Vector2(1, 1)
	)
	# It keeps following.
	anchor.global_position = Vector3(-1, 0.5, 0)
	await get_tree().process_frame
	expected = _camera.unproject_position(Vector3(-1, 1, 0))
	assert_vector(_bubble.position + _bubble.get_tail_tip()).is_equal_approx(
		expected, Vector2(1, 1)
	)
	anchor.free()


func test_parks_off_screen_when_anchor_is_behind_camera() -> void:
	_bubble.set_text("pickup")
	_bubble.anchor_at(Vector3(0, 0, 20))
	_bubble.popup()
	await get_tree().process_frame
	assert_float(_bubble.position.x).is_less(-1000.0)


func test_pop_animation_ends_full_size() -> void:
	_bubble.pop_time = 0.05
	_bubble.set_text("pickup")
	_bubble.anchor_at(Vector3.ZERO)
	_bubble.popup()
	assert_float(_bubble.scale.x).is_less(1.0)
	await await_millis(150)
	assert_vector(_bubble.scale).is_equal_approx(Vector2.ONE, Vector2(0.01, 0.01))
	assert_float(_bubble.modulate.a).is_equal_approx(1.0, 0.01)
