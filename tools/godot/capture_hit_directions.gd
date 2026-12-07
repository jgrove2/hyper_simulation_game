extends SceneTree
## Records a void taking blows from the front, back, left and right (light
## sword swings, heavy overheads, a hook to the head and a rising cut low)
## from a second void, as PNG frames for the hit-reaction review. Needs a
## window (headless renders nothing):
##
##   timeout 300 $GODOT_BIN --path . --fixed-fps 60 \
##     -s res://tools/godot/capture_hit_directions.gd -- <out_dir> [case ...]
##
## Frames land in <out_dir>/<case>/NNN.png (every 2nd frame, 30 fps). A
## bootstrap like capture_void_animations.gd: the runner names game classes.


func _initialize() -> void:
	root.size = Vector2i(720, 540)
	_start.call_deferred()


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	var runner: Node = load("res://tools/godot/hit_direction_capture_runner.gd").new()
	runner.out_dir = args[0] if args.size() > 0 else "user://hit_capture"
	runner.only = args.slice(1)
	root.add_child(runner)
	# Any script error leaves the runner stuck; never leave a window behind.
	create_timer(280.0).timeout.connect(quit.bind(1))
