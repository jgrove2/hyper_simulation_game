extends SceneTree
## Renders overview screenshots of the zoo: the whole ring from above, the
## training ground and the two filled arenas. Needs a window (headless draws
## nothing) and always quits itself:
## timeout 300 godot --path . -s tools/godot/capture_zoo_overview.gd -- <out dir>

const ZOO := "res://worlds/zoo/zoo.tscn"
const SIZE := Vector2i(1600, 900)
const SETTLE_FRAMES := 150
## name -> [look at, yaw degrees, pitch degrees, distance m, fov]. fov 0 = orthographic.
const VIEWS := {
	"overview": [Vector3(0, 0, 0), 0.0, 90.0, 120.0, 0.0],
	"training_ground": [Vector3(0, 0, -1), 0.0, 38.0, 17.0, 50.0],
	"display_west": [Vector3(-5.5, 0.5, -2.5), 0.0, 28.0, 6.5, 50.0],
	"display_east": [Vector3(4.5, 0.3, -1.5), 0.0, 32.0, 4.0, 50.0],
	"display_clothing": [Vector3(0, 0.2, 2.5), 0.0, 35.0, 7.5, 50.0],
	"arena_voids": [Vector3(0, 0, -42), 0.0, 40.0, 19.0, 50.0],
	"arena_wolves": [Vector3(21, 0, -36.4), 30.0, 40.0, 19.0, 50.0],
	"ring": [Vector3(0, 0, -8), 0.0, 32.0, 70.0, 50.0],
}

var _out := "user://zoo_overview"
var _camera: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	root.size = SIZE
	create_timer(240.0).timeout.connect(quit.bind(1))
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var world: Node3D = load(ZOO).instantiate()
	root.add_child(world)
	_camera = Camera3D.new()
	_camera.far = 400.0
	root.add_child(_camera)
	_camera.make_current()
	for view: String in VIEWS:
		_place(VIEWS[view])
		for i in SETTLE_FRAMES:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := _out.path_join(view + ".png")
		root.get_texture().get_image().save_png(path)
		print("saved ", path)
	quit()


func _place(view: Array) -> void:
	var target: Vector3 = view[0]
	var yaw := deg_to_rad(view[1])
	var pitch := deg_to_rad(view[2])
	var distance: float = view[3]
	var fov: float = view[4]
	var back := Vector3(sin(yaw), 0, cos(yaw)) * cos(pitch) + Vector3.UP * sin(pitch)
	if fov <= 0.0:
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.size = distance * 1.1
		_camera.global_position = target + Vector3.UP * 150.0
		_camera.look_at(target, Vector3.FORWARD)
	else:
		_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		_camera.fov = fov
		_camera.global_position = target + back * distance
		_camera.look_at(target, Vector3.UP)
