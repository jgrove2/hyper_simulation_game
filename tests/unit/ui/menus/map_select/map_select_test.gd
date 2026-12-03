extends GdUnitTestSuite
## The map select menu: a button per map and going back.

const MAP_SELECT := preload("res://ui/menus/map_select/map_select.tscn")

var _select: MapSelect
var _map_a: MapData
var _map_b: MapData


func before_test() -> void:
	_map_a = _make_map(&"alpha", "Alpha")
	_map_b = _make_map(&"beta", "Beta")
	var catalog := MapCatalog.new()
	catalog.maps = [_map_a, _map_b]
	_select = MAP_SELECT.instantiate()
	_select.use_router = false
	_select.catalog = catalog
	add_child(_select)


func after_test() -> void:
	_select.free()


func _make_map(id: StringName, display_name: String) -> MapData:
	var map := MapData.new()
	map.id = id
	map.display_name = display_name
	map.scene_path = "res://worlds/zoo/zoo.tscn"
	return map


func test_one_button_per_map() -> void:
	var buttons := _select.get_map_buttons()
	assert_int(buttons.size()).is_equal(2)
	assert_str(buttons[0].text).is_equal("Alpha")
	assert_str(buttons[1].text).is_equal("Beta")


func test_pressing_map_emits_it() -> void:
	var picked: Array[MapData] = []
	_select.map_selected.connect(func(m: MapData) -> void: picked.append(m))
	_select.get_map_buttons()[1].pressed.emit()
	assert_array(picked).contains_exactly([_map_b])


func test_back_button_emits() -> void:
	var count := [0]
	_select.back_pressed.connect(func() -> void: count[0] += 1)
	_select.back_button.pressed.emit()
	assert_int(count[0]).is_equal(1)


func test_ui_cancel_goes_back() -> void:
	var count := [0]
	_select.back_pressed.connect(func() -> void: count[0] += 1)
	var event := InputEventAction.new()
	event.action = &"ui_cancel"
	event.pressed = true
	_select._unhandled_input(event)
	assert_int(count[0]).is_equal(1)


func test_default_catalog_offers_game_zoo() -> void:
	var real := MAP_SELECT.instantiate() as MapSelect
	real.use_router = false
	add_child(real)
	var buttons := real.get_map_buttons()
	assert_int(buttons.size()).is_equal(1)
	assert_str(buttons[0].text).is_equal("Game Zoo")
	real.free()
