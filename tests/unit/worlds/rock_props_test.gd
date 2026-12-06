extends GdUnitTestSuite
## Rock props built by tools/godot/build_rock_props.gd and the pebble scatter.

const ROCKS := "res://worlds/shared/props/rocks/"


func _rock(name: String) -> StaticBody3D:
	return auto_free((load(ROCKS + name + ".tscn") as PackedScene).instantiate())


func test_rocks_stand_on_the_ground_with_a_hull() -> void:
	for name in ["rock_medium_v1", "rock_large_v2", "rock_huge_v3", "rock_slanted_v1"]:
		var rock := _rock(name)
		var collision := rock.get_node("Collision") as CollisionShape3D
		assert_object(collision.shape).is_instanceof(ConvexPolygonShape3D)
		var lowest := INF
		for p in (collision.shape as ConvexPolygonShape3D).points:
			lowest = minf(lowest, p.y)
		assert_float(lowest).is_between(-0.02, 0.06)
		assert_bool(rock.is_in_group(&"grass_blocker")).is_true()


func test_small_rocks_are_only_drawn() -> void:
	var rock := _rock("rock_small_v1")
	assert_object(rock.get_node_or_null("Collision")).is_null()
	assert_bool(rock.is_in_group(&"grass_blocker")).is_false()


func test_scatter_places_every_copy_outside_the_kept_spots() -> void:
	var scatter: PropScatter = auto_free(PropScatter.new())
	scatter.count = 50
	scatter.size = Vector2(10, 10)
	scatter.keep_clear = [Vector3(0, 0, 3)]
	var placements := scatter.compute_placements([BoxMesh.new(), SphereMesh.new()])
	assert_int(placements[0].size() + placements[1].size()).is_equal(50)
	for copies: Array in placements:
		for copy: Transform3D in copies:
			assert_float(Vector2(copy.origin.x, copy.origin.z).length()).is_greater_equal(3.0)
			assert_float(copy.origin.y).is_greater(0.0)


func test_rocks_clear_the_grass_under_them() -> void:
	var grass: GrassField = auto_free(GrassField.new())
	grass.size = Vector2(10, 10)
	add_child(grass)
	var rock := _rock("rock_large_v1")
	rock.position = Vector3(2, 0, 2)
	add_child(rock)
	grass.clear_under_blockers()
	var centre := grass.world_to_map(Vector3(2, 0, 2))
	assert_float(grass.density_image.get_pixelv(centre).r).is_equal(0.0)
	var away := grass.world_to_map(Vector3(-3, 0, -3))
	assert_float(grass.density_image.get_pixelv(away).r).is_greater(0.0)
