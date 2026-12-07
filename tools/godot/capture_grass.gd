extends SceneTree
## Renders the Game Zoo grass from the player's over-the-shoulder camera, for
## reviewing draw distance and wind. Needs a window (headless renders nothing):
##
##   timeout 420 $GODOT_BIN --path . --fixed-fps 30 \
##     -s res://tools/godot/capture_grass.gd -- <out_dir>
##
## For each view it writes <out_dir>/<view>.png, a short run of wind frames
## <out_dir>/<view>/NNN.png and the grass render cost to <out_dir>/stats.txt.
## Every path ends in quit(), and a timer quits if a script error stalls it.

const ZOO := "res://worlds/zoo/zoo.tscn"
const SIZE := Vector2i(960, 540)
const SETTLE_FRAMES := 90
const WIND_FRAMES := 240
const WIND_STEP := 3
const MEASURE_FRAMES := 90
## name -> [pivot, yaw degrees, pitch degrees, zoom metres], like CameraRig.
const VIEWS := {
	"shoulder": [Vector3(0, 1.4, 12), 0.0, 22.0, 5.0],
	"wide": [Vector3(0, 1.4, 14), 0.0, 38.0, 14.0],
	"low": [Vector3(-12, 1.4, 6), -60.0, 6.0, 4.0],
}

var _out := "user://grass_capture"
var _camera: Camera3D
var _drawn := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	root.size = SIZE
	create_timer(400.0).timeout.connect(quit.bind(1))
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var world: Node3D = load(ZOO).instantiate()
	root.add_child(world)
	_camera = Camera3D.new()
	_camera.fov = 45.0
	root.add_child(_camera)
	_camera.make_current()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	RenderingServer.frame_post_draw.connect(func() -> void: _drawn = true)
	var stats := FileAccess.open(_out.path_join("stats.txt"), FileAccess.WRITE)
	for view: String in VIEWS:
		_place(VIEWS[view])
		for i in SETTLE_FRAMES:
			await _next_frame()
		var grass_node: Node3D = world.get_node("Grass")
		var cost := await _measure()
		grass_node.visible = false
		await _next_frame()
		var bare := await _measure()
		grass_node.visible = true
		await _next_frame()
		var grass := _grass_counts(world)
		stats.store_line(("%s: gpu %.2f ms (%.2f without grass), %d primitives (%d), " +
			"%d draw calls (%d), %d/%d tufts in %d chunks") % [
			view, cost.x, bare.x, cost.y, bare.y, cost.z, bare.z, grass.x, grass.y, grass.z
		])
		root.get_texture().get_image().save_png(_out.path_join(view + ".png"))
		DirAccess.make_dir_recursive_absolute(_out.path_join(view))
		for i in WIND_FRAMES:
			await _next_frame()
			if i % WIND_STEP == 0:
				var path := _out.path_join(view).path_join("%03d.png" % (i / WIND_STEP))
				root.get_texture().get_image().save_png(path)
	stats.close()
	quit()


## Mean GPU milliseconds, primitives and draw calls over MEASURE_FRAMES frames.
func _measure() -> Vector3:
	var total := Vector3.ZERO
	for i in MEASURE_FRAMES:
		await _next_frame()
		total += Vector3(
			RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		)
	return total / MEASURE_FRAMES


func _place(view: Array) -> void:
	var pivot := Transform3D(Basis.from_euler(Vector3(
		-deg_to_rad(view[2]), deg_to_rad(view[1]), 0.0
	), EULER_ORDER_YXZ), view[0])
	_camera.global_transform = pivot.translated_local(Vector3(0.6, 0.0, view[3]))


func _next_frame() -> void:
	_drawn = false
	while not _drawn:
		await process_frame


## Visible tufts, total tufts and live chunks under the world's grass field.
func _grass_counts(world: Node) -> Vector3i:
	var counts := Vector3i.ZERO
	for chunk in world.find_children("*", "MultiMeshInstance3D", true, false):
		var instances: MultiMesh = chunk.multimesh
		if instances == null or not chunk.is_visible_in_tree():
			continue
		var visible := instances.visible_instance_count
		counts.x += instances.instance_count if visible < 0 else visible
		counts.y += instances.instance_count
		counts.z += 1
	return counts
