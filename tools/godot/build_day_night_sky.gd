extends SceneTree
## Builds worlds/shared/sky/day_night_sky.tscn: a Sky3D (addons/sky_3d) set up
## for this game, with a DayNightCycle child that runs its clock. Sky3D makes
## its SunLight, MoonLight, SkyDome and TimeOfDay children when it enters the
## tree; this saves them into the scene so they can be tuned in the editor.
## godot --headless --path . -s tools/godot/build_day_night_sky.gd

const OUT := "res://worlds/shared/sky/day_night_sky.tscn"


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	var sky := Sky3D.new()
	sky.name = "DayNightSky"
	root.add_child(sky)
	await process_frame

	# Sky3D made its own environment on entering the tree.
	var env := sky.environment
	# The zoo's old glow, so glowing eyes still bloom.
	env.glow_enabled = true
	env.glow_intensity = 1.2
	env.glow_strength = 1.1
	env.glow_hdr_threshold = 1.05

	sky.game_time_enabled = false
	sky.editor_time_enabled = false
	sky.current_time = 9.0
	# DayNightCycle places the sun, moon and stars itself; TimeOfDay's own
	# clock stays off.
	sky.tod.celestials_calculations = TimeOfDay.CelestialMode.SIMPLE
	# Fog is the far haze over the horizon; the arena is small and seen from
	# above, so it only greys the ground.
	sky.fog_enabled = false
	sky.sun.shadow_enabled = true
	sky.sun.directional_shadow_max_distance = 60.0
	sky.moon.shadow_enabled = true
	sky.moon.directional_shadow_max_distance = 60.0
	sky.sun_energy = 1.0
	sky.moon_energy = 0.5

	var cycle := DayNightCycle.new()
	cycle.name = "DayNightCycle"
	sky.add_child(cycle)

	for child in sky.get_children():
		child.owner = sky
	var packed := PackedScene.new()
	var err := packed.pack(sky)
	if err == OK:
		DirAccess.make_dir_recursive_absolute(OUT.get_base_dir())
		err = ResourceSaver.save(packed, OUT)
	print("saved %s: %s" % [OUT, error_string(err)])
	quit(0 if err == OK else 1)
