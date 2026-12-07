extends GdUnitTestSuite
## Arena: its ground circle, curb stones, sign and the grass it clears.

const PEBBLE := preload("res://assets/props/geology/pebbles/pebble_dirt_v1.glb")

var _root: Node3D


func before_test() -> void:
	_root = Node3D.new()
	add_child(_root)


func after_test() -> void:
	_root.free()


func _arena(at: Vector3, grass: GrassField = null) -> Arena:
	var arena := Arena.new()
	arena.title = "Arena 9: empty"
	arena.radius = 3.0
	arena.position = at
	arena.grass_field = grass
	arena.curb_models = [PEBBLE]
	_root.add_child(arena)
	return arena


func test_surface_is_a_circle_round_the_arena_in_the_grass_space() -> void:
	var grass := GrassField.new()
	grass.position = Vector3(1, 0, 0)
	_root.add_child(grass)
	var arena := _arena(Vector3(5, 0, -2))
	var surface := arena.make_surface(grass)
	assert_int(surface.outline.size()).is_equal(Arena.OUTLINE_POINTS)
	assert_int(surface.surface).is_equal(GrassSurface.Surface.DIRT)
	for point in surface.outline:
		assert_float(point.distance_to(Vector2(4, -2))).is_equal_approx(3.0, 0.001)


func test_ground_clears_the_grass_whether_it_was_built_or_not() -> void:
	var grass := GrassField.new()
	grass.size = Vector2(20, 20)
	grass.patchiness = 0.0
	grass.blades_per_square_metre = 0.0
	_root.add_child(grass)
	assert_float(grass.get_density_at(Vector3(5, 0, 0))).is_greater(0.0)
	# The grass is already built, so the arena has it rebuilt.
	_arena(Vector3(5, 0, 0), grass)
	assert_int(grass.surfaces.size()).is_equal(1)
	assert_float(grass.get_density_at(Vector3(5, 0, 0))).is_equal(0.0)
	assert_float(grass.get_density_at(Vector3(5, 0, 2.5))).is_equal(0.0)
	assert_float(grass.get_density_at(Vector3(-5, 0, 0))).is_greater(0.0)


func test_curb_and_sign() -> void:
	var arena := _arena(Vector3.ZERO)
	var decor := arena.get_child(0, true)
	# Stones about every curb_spacing round the edge, plus the post and the sign.
	assert_int(decor.get_child_count()).is_equal(
		roundi(TAU * arena.radius / arena.curb_spacing) + 2
	)
	for stone in decor.get_children():
		if stone is Label3D or stone.name == "Post":
			continue
		assert_float(Vector2(stone.position.x, stone.position.z).length()).is_equal_approx(
			arena.radius, 0.01
		)
	assert_str(arena.get_sign().text).is_equal("Arena 9: empty")
	assert_vector(arena.get_sign().position * Vector3(1, 0, 1)).is_equal_approx(
		Vector3(0, 0, arena.radius + 0.6), Vector3.ONE * 0.001
	)
	# Decoration is not part of the arena's content.
	assert_int(arena.get_child_count()).is_equal(0)


func test_no_title_means_no_sign() -> void:
	var arena := _arena(Vector3.ZERO)
	arena.title = ""
	assert_object(arena.get_sign()).is_null()


func test_contains_ignores_height() -> void:
	var arena := _arena(Vector3(10, 0, 0))
	assert_bool(arena.contains(Vector3(12, 5, 2))).is_true()
	assert_bool(arena.contains(Vector3(10, 0, 3.5))).is_false()
