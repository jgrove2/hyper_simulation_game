extends SceneTree
## Close-ups of the voids in the Game Zoo, for reviewing how their skin reads.
## Needs a window (headless renders nothing):
##
##   timeout 300 $GODOT_BIN --path . --fixed-fps 30 \
##     -s res://tools/godot/capture_void_skin.gd -- <out_dir>
##
## Writes <out_dir>/<void name>_<view>.png for the first voids the zoo spawns.
## Every path ends in quit(), and a timer quits if a script error stalls it.

const ZOO := "res://worlds/zoo/zoo.tscn"
const SIZE := Vector2i(960, 720)
const SETTLE_FRAMES := 120
const MAX_VOIDS := 3
## view -> [yaw around the void in degrees, distance in metres, eye height].
const VIEWS := {
	"front": [0.0, 2.4, 1.3],
	"three_quarter": [40.0, 2.0, 1.5],
}

var _out := "user://void_skin_capture"
var _camera: Camera3D
var _drawn := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	root.size = SIZE
	create_timer(280.0).timeout.connect(quit.bind(1))
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var world: Node3D = load(ZOO).instantiate()
	root.add_child(world)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	root.add_child(_camera)
	_camera.make_current()
	RenderingServer.frame_post_draw.connect(func() -> void: _drawn = true)
	for i in SETTLE_FRAMES:
		await _next_frame()
	var voids := world.find_children("*", "VoidCreature", true, false)
	var taken := 0
	for body: Node3D in voids:
		if taken >= MAX_VOIDS or not body.is_visible_in_tree():
			continue
		taken += 1
		for view: String in VIEWS:
			_place(body, VIEWS[view])
			for i in 10:
				await _next_frame()
			var path := _out.path_join("%s_%s.png" % [body.name, view])
			root.get_texture().get_image().save_png(path)
	print("captured %d voids" % taken)
	quit()


## Puts the camera in front of the void (its +Z model forward), turned by yaw.
func _place(body: Node3D, view: Array) -> void:
	var forward := body.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.BACK
	var offset: Vector3 = forward.rotated(Vector3.UP, deg_to_rad(view[0])) * view[1]
	var target := body.global_position + Vector3(0, 1.1, 0)
	_camera.global_position = body.global_position + offset + Vector3(0, view[2], 0)
	_camera.look_at(target)


func _next_frame() -> void:
	_drawn = false
	while not _drawn:
		await process_frame
