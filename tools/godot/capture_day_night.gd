extends SceneTree
## Records the zoo through a whole day and night as numbered PNG frames, for
## the PR GIFs. Steps the DayNightCycle's clock instead of waiting 26 minutes.
## Needs a window (headless draws nothing) and always quits itself:
## timeout 900 godot --path . -s tools/godot/capture_day_night.gd -- <out dir> <view> [frames]
## view: "ground" (the game's camera over the training ground) or "sky"
## (standing in the training ground, turning to follow the sun by day and the
## moon by night, so both are seen rising and setting).

const ZOO := "res://worlds/zoo/zoo.tscn"
const SIZE := Vector2i(960, 540)
const SETTLE_FRAMES := 6
## view -> [look at, yaw degrees, pitch degrees, distance m, fov].
const VIEWS := {
	"ground": [Vector3(0, 0, -1), 0.0, 30.0, 12.0, 50.0],
	"sky": [Vector3(0, 1.7, 4), 0.0, 0.0, 0.0, 80.0],
}

var _out := "user://day_night"
var _view := "ground"
var _frames := 104


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_view = args[1]
	if args.size() > 2:
		_frames = int(args[2])
	root.size = SIZE
	create_timer(840.0).timeout.connect(quit.bind(1))
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var world: Node3D = load(ZOO).instantiate()
	root.add_child(world)
	var sky: Sky3D = world.get_node("DayNightSky")
	sky.contribution_tween_time = 0.0
	var cycle: DayNightCycle = sky.get_node("DayNightCycle")
	cycle.paused = true
	var camera := Camera3D.new()
	camera.far = 400.0
	root.add_child(camera)
	camera.make_current()
	_place(camera, VIEWS[_view])
	for i in 90:
		await process_frame
	var length := cycle.get_cycle_seconds()
	# Start a little before sunrise so the GIF opens on dawn.
	var start := length - 40.0
	for f in _frames:
		var elapsed := fmod(start + length * f / _frames, length)
		cycle.set_hour(DayNightCycle.hour_for_elapsed(elapsed, cycle.day_minutes, cycle.night_minutes))
		if _view == "sky":
			_follow(camera, sky, cycle)
		for i in SETTLE_FRAMES:
			await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_stamp(image, elapsed, cycle)
		image.save_png(_out.path_join("%s_%03d.png" % [_view, f]))
	print("saved %d frames to %s" % [_frames, _out])
	quit()


## Progress bar along the bottom: gold by day, blue by night, white marker now.
func _stamp(image: Image, elapsed: float, cycle: DayNightCycle) -> void:
	var w := image.get_width()
	var h := image.get_height()
	var day_w := int(w * cycle.day_minutes / (cycle.day_minutes + cycle.night_minutes))
	image.fill_rect(Rect2i(0, h - 8, day_w, 8), Color(0.95, 0.75, 0.25))
	image.fill_rect(Rect2i(day_w, h - 8, w - day_w, 8), Color(0.2, 0.25, 0.55))
	var x := int(w * elapsed / cycle.get_cycle_seconds())
	image.fill_rect(Rect2i(clampi(x - 2, 0, w - 4), h - 14, 4, 14), Color.WHITE)


## Faces the camera along the ground towards the sun (by day) or moon (by
## night), looking a little up so the horizon sits low in the picture.
func _follow(camera: Camera3D, sky: Sky3D, cycle: DayNightCycle) -> void:
	var light := sky.sun if cycle.is_day() else sky.moon
	var to_body := light.global_basis.z
	var flat := Vector3(to_body.x, 0.0, to_body.z)
	if flat.length() < 0.05:
		flat = Vector3.BACK
	var forward := flat.normalized() * cos(deg_to_rad(28.0)) + Vector3.UP * sin(deg_to_rad(28.0))
	camera.look_at(camera.global_position + forward, Vector3.UP)


func _place(camera: Camera3D, view: Array) -> void:
	var target: Vector3 = view[0]
	var yaw := deg_to_rad(view[1])
	var pitch := deg_to_rad(view[2])
	var distance: float = view[3]
	var back := Vector3(sin(yaw), 0, cos(yaw)) * cos(pitch) + Vector3.UP * sin(pitch)
	camera.fov = view[4]
	if distance <= 0.0:
		camera.global_position = target
		return
	camera.global_position = target + back * distance
	camera.look_at(target, Vector3.UP)
