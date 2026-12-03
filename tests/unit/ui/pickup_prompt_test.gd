extends GdUnitTestSuite
## PickupPrompt: the small tag and outline on the focused item.

const PICKUP := preload("res://entities/pickups/item_pickup.tscn")
const PLAYER := preload("res://entities/characters/player/player.tres")
const POTION := preload("res://items/consumables/health_potion.tres")
const BREAD := preload("res://items/consumables/bread.tres")
const CAP := preload("res://items/equipment/leather_cap.tres")

var _camera: Camera3D
var _player: VoidCreature
var _pickups: PickupComponent
var _prompt: PickupPrompt


func before_test() -> void:
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.global_position = Vector3(0, 6, 8)
	_camera.look_at(Vector3.ZERO)
	_camera.make_current()
	_player = PLAYER.instantiate() as VoidCreature
	add_child(_player)
	_player.set_physics_process(false)
	_pickups = _player.get_node("PickupComponent") as PickupComponent
	_pickups.set_physics_process(false)
	_prompt = _player.get_node("PickupPrompt") as PickupPrompt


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
	pickup.global_position = pos
	return pickup


func _press() -> void:
	_player.controller.interact_override = true
	_pickups.update()
	_player.controller.interact_override = null


func test_player_has_a_prompt_wired_to_its_pickup_component() -> void:
	assert_object(_prompt.pickups).is_same(_pickups)
	assert_bool(_prompt.is_shown()).is_false()


## Holds show pickups.
func _reveal() -> void:
	_player.controller.show_pickups_override = true
	_pickups.update()


func _escape() -> void:
	var esc := InputEventAction.new()
	esc.action = &"pause"
	esc.pressed = true
	_prompt._input(esc)


## Every ringed item in the world.
func _ringed() -> Array:
	return get_tree().get_nodes_in_group(&"item_pickup").filter(
		func(p: ItemPickup) -> bool: return p.highlighted
	)


func test_tag_needs_show_pickups_but_the_ring_does_not() -> void:
	var potion := _spawn(POTION, Vector3(0.5, 0, 0))
	_pickups.update()
	assert_array(_ringed()).contains_exactly([potion])
	assert_bool(potion.get_outline().visible).is_true()
	assert_bool(_prompt.is_shown()).is_false()
	# Holding interact names nothing either.
	_player.controller.interact_held_override = true
	_press()
	for i in 60:
		_pickups.update()
	assert_bool(_prompt.is_shown()).is_false()
	assert_bool(potion.highlighted).is_true()
	_reveal()
	assert_bool(_prompt.is_shown() and potion.highlighted).is_true()
	_player.controller.show_pickups_override = false
	_pickups.update()
	assert_bool(_prompt.is_shown()).is_false()
	assert_array(_ringed()).contains_exactly([potion])


func test_no_ring_with_nothing_in_reach() -> void:
	var potion := _spawn(POTION, Vector3(_pickups.reach + 0.05, 0, 0))
	_pickups.update()
	assert_array(_ringed()).is_empty()
	_player.global_position = Vector3(0.1, 0, 0)
	_pickups.update()
	assert_array(_ringed()).contains_exactly([potion])
	_player.global_position = Vector3(-0.1, 0, 0)
	_pickups.update()
	assert_array(_ringed()).is_empty()


func test_the_dead_see_no_ring() -> void:
	_spawn(POTION, Vector3(0.5, 0, 0))
	_pickups.update()
	_player.health.take_damage(10000.0)
	_pickups.update()
	assert_array(_ringed()).is_empty()


func test_the_ring_follows_turning_walking_and_the_mouse() -> void:
	_player.facing.face_towards(Vector3.RIGHT)
	var east := _spawn(POTION, Vector3(1.0, 0, 0))
	var west := _spawn(CAP, Vector3(-1.0, 0, 0))
	_pickups.update()
	assert_array(_ringed()).contains_exactly([east])
	_player.facing.face_towards(Vector3.LEFT)
	_pickups.update()
	assert_array(_ringed()).contains_exactly([west])
	_player.global_position = Vector3(1.0, 0, 0)
	_pickups.update()
	assert_array(_ringed()).contains_exactly([east])
	_player.global_position = Vector3.ZERO
	_pickups.set_hovered(west)
	_pickups.update()
	assert_array(_ringed()).contains_exactly([west])


func test_interact_takes_the_ringed_item_each_time() -> void:
	_player.facing.face_towards(Vector3.RIGHT)
	for x: float in [0.7, -0.9, 1.3]:
		_spawn([POTION, BREAD, CAP][[0.7, -0.9, 1.3].find(x)], Vector3(x, 0, 0.2))
	_pickups.update()
	for left in [2, 1, 0]:
		var ringed := _ringed()
		assert_int(ringed.size()).is_equal(1)
		assert_object(ringed[0]).is_same(_pickups.focused)
		var got: Array = []
		(ringed[0] as ItemPickup).picked_up.connect(
			func(_by: Node, item: ItemData, _n: int) -> void: got.append(item)
		)
		var wanted: ItemData = (ringed[0] as ItemPickup).item
		_press()
		assert_array(got).contains_exactly([wanted])
		assert_bool((ringed[0] as ItemPickup).is_queued_for_deletion()).is_true()
		# The ring moves on to the next one at once.
		assert_int(_ringed().size()).is_equal(mini(left, 1))
	assert_bool(_prompt.is_shown()).is_false()


func test_a_tap_never_shows_the_tag() -> void:
	var potion := _spawn(POTION, Vector3(0.5, 0, 0))
	_press()
	assert_bool(potion.is_queued_for_deletion()).is_true()
	assert_bool(potion.highlighted).is_false()
	assert_bool(_prompt.is_shown()).is_false()


func test_names_the_focused_item_over_it() -> void:
	var potion := _spawn(POTION, Vector3(0.5, 0, 0))
	_reveal()
	assert_str(_prompt.tag.get_text()).is_equal("F Health Potion")
	_prompt.update_position()
	var expected := _camera.unproject_position(
		potion.global_position + Vector3.UP * _prompt.anchor_height
	)
	var rect := _prompt.get_tag_rect()
	assert_vector(Vector2(rect.get_center().x, rect.end.y)).is_equal_approx(expected, Vector2(1, 1))
	# Compact: one line, nothing like the old bubble.
	assert_float(rect.size.y).is_less(32.0)


func test_goes_when_out_of_reach() -> void:
	var potion := _spawn(POTION, Vector3(0.5, 0, 0))
	_reveal()
	assert_bool(potion.highlighted).is_true()
	_player.global_position = Vector3(10, 0, 0)
	_pickups.update()
	assert_bool(_prompt.is_shown()).is_false()
	assert_bool(potion.highlighted).is_false()


func test_several_items_show_the_place_and_the_outline_follows() -> void:
	_player.facing.face_towards(Vector3.RIGHT)
	var potion := _spawn(POTION, Vector3(0.7, 0, 0))
	var cap := _spawn(CAP, Vector3(1.0, 0, 0))
	_reveal()
	assert_str(_prompt.tag.get_text()).is_equal("F Health Potion 1/2")
	_pickups.cycle_focus()
	assert_str(_prompt.tag.get_text()).is_equal("F %s 2/2" % CAP.display_name)
	assert_bool(potion.highlighted).is_false()
	assert_bool(cap.highlighted).is_true()


func test_esc_cancels_and_hides_it() -> void:
	var potion := _spawn(POTION, Vector3(0.7, 0, 0))
	_reveal()
	_escape()
	assert_bool(_pickups.revealing or _prompt.is_shown()).is_false()
	# It is still what interact takes.
	assert_bool(potion.highlighted).is_true()
	# Still holding it doesn't bring it back; a new press does.
	_pickups.update()
	assert_bool(_pickups.revealing).is_false()
	_player.controller.show_pickups_override = false
	_pickups.update()
	assert_bool(potion.is_queued_for_deletion()).is_false()
	_reveal()
	assert_bool(_pickups.revealing and _prompt.is_shown()).is_true()


func test_esc_is_left_to_the_pause_menu_otherwise() -> void:
	_spawn(POTION, Vector3(0.7, 0, 0))
	_pickups.update()
	var esc := InputEventAction.new()
	esc.action = &"pause"
	esc.pressed = true
	get_viewport().push_input(esc)
	assert_bool(get_viewport().is_input_handled()).is_false()
	_reveal()
	get_viewport().push_input(esc)
	assert_bool(get_viewport().is_input_handled()).is_true()
