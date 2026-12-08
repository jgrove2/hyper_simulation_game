extends GdUnitTestSuite
## DayNightCycle: the 20 minute day / 6 minute night clock and the Sky3D
## sun and moon it drives.

const SKY := "res://worlds/shared/sky/day_night_sky.tscn"


func _sky() -> Sky3D:
	var sky: Sky3D = auto_free((load(SKY) as PackedScene).instantiate())
	add_child(sky)
	return sky


func test_day_is_twenty_minutes_and_night_six() -> void:
	assert_float(DayNightCycle.hour_for_elapsed(0.0, 20.0, 6.0)).is_equal_approx(6.0, 0.001)
	assert_float(DayNightCycle.hour_for_elapsed(600.0, 20.0, 6.0)).is_equal_approx(12.0, 0.001)
	assert_float(DayNightCycle.hour_for_elapsed(1200.0, 20.0, 6.0)).is_equal_approx(18.0, 0.001)
	assert_float(DayNightCycle.hour_for_elapsed(1380.0, 20.0, 6.0)).is_equal_approx(0.0, 0.001)
	assert_float(DayNightCycle.hour_for_elapsed(1560.0, 20.0, 6.0)).is_equal_approx(6.0, 0.001)
	assert_bool(DayNightCycle.is_day_at(1199.0, 20.0)).is_true()
	assert_bool(DayNightCycle.is_day_at(1201.0, 20.0)).is_false()


func test_elapsed_for_hour_inverts_the_clock() -> void:
	for hour in [0.0, 3.5, 6.0, 9.25, 12.0, 17.9, 18.0, 21.0, 23.5]:
		var elapsed := DayNightCycle.elapsed_for_hour(hour, 20.0, 6.0)
		assert_float(DayNightCycle.hour_for_elapsed(elapsed, 20.0, 6.0)).is_equal_approx(hour, 0.001)


func test_sun_rises_east_crosses_south_and_sets_west() -> void:
	var eps := Vector3.ONE * 0.001
	assert_vector(DayNightCycle.sun_direction(6.0, 55.0)).is_equal_approx(Vector3.RIGHT, eps)
	assert_vector(DayNightCycle.sun_direction(18.0, 55.0)).is_equal_approx(Vector3.LEFT, eps)
	var noon := DayNightCycle.sun_direction(12.0, 55.0)
	assert_float(rad_to_deg(asin(noon.y))).is_equal_approx(55.0, 0.01)
	assert_float(noon.z).is_greater(0.0)
	assert_float(DayNightCycle.sun_direction(0.0, 55.0).y).is_less(0.0)


func test_sun_lights_the_day_and_moon_the_night() -> void:
	var sky := _sky()
	var cycle: DayNightCycle = sky.get_node("DayNightCycle")
	cycle.set_hour(12.0)
	assert_bool(cycle.is_day()).is_true()
	assert_float(sky.sun.light_energy).is_greater(0.9)
	assert_float(sky.moon.light_energy).is_equal(0.0)
	# The light shines down, from the south.
	assert_float((-sky.sun.global_basis.z).y).is_less(-0.8)
	cycle.set_hour(0.0)
	assert_bool(cycle.is_day()).is_false()
	assert_float(sky.sun.light_energy).is_equal(0.0)
	assert_float(sky.moon.light_energy).is_greater(0.2)
	assert_float((-sky.moon.global_basis.z).y).is_less(-0.8)


func test_sunset_light_is_warm_and_dim() -> void:
	var sky := _sky()
	var cycle: DayNightCycle = sky.get_node("DayNightCycle")
	cycle.set_hour(12.0)
	var noon_color := sky.sun.light_color
	cycle.set_hour(17.97)
	assert_float(sky.sun.light_color.b).is_less(noon_color.b)
	assert_float(sky.sun.light_energy).is_less(1.0)
	assert_float(sky.sun.light_energy).is_greater(0.0)


func test_clock_runs_and_signals_night_and_day() -> void:
	var sky := _sky()
	var cycle: DayNightCycle = sky.get_node("DayNightCycle")
	cycle.set_hour(6.0)
	var events: Array[String] = []
	cycle.night_started.connect(func() -> void: events.append("night"))
	cycle.day_started.connect(func() -> void: events.append("day"))
	cycle._process(19.0 * 60.0)
	assert_bool(cycle.is_day()).is_true()
	cycle._process(2.0 * 60.0)
	assert_bool(cycle.is_day()).is_false()
	cycle._process(5.0 * 60.0)
	assert_bool(cycle.is_day()).is_true()
	assert_array(events).is_equal(["night", "day"])
	assert_float(cycle.get_hour()).is_equal_approx(6.0, 0.001)


func test_paused_clock_stands_still() -> void:
	var sky := _sky()
	var cycle: DayNightCycle = sky.get_node("DayNightCycle")
	cycle.paused = true
	var before := cycle.get_hour()
	cycle._process(120.0)
	assert_float(cycle.get_hour()).is_equal(before)


func test_zoo_has_the_day_night_sky() -> void:
	var zoo: Node3D = auto_free((load("res://worlds/zoo/zoo.tscn") as PackedScene).instantiate())
	var sky := zoo.get_node_or_null("DayNightSky") as Sky3D
	assert_object(sky).is_not_null()
	var cycle := sky.get_node("DayNightCycle") as DayNightCycle
	assert_float(cycle.day_minutes).is_equal(20.0)
	assert_float(cycle.night_minutes).is_equal(6.0)
