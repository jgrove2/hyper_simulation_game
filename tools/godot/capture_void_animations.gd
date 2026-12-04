extends SceneTree
## Records the void's animations as PNG frames, one folder per scenario, for
## before/after reviews of the animation work. Needs a window (headless
## renders nothing) and a fixed frame rate so every run lines up:
##
##   timeout 300 $GODOT_BIN --path . --fixed-fps 60 \
##     -s res://tools/godot/capture_void_animations.gd -- <out_dir> [scenario ...]
##
## Frames land in <out_dir>/<scenario>/NNN.png (every 4th frame, 15 fps).
## tools/make_anim_strips.py turns them into GIFs and frame strips.
## A bootstrap: the runner names game classes that need the autoloads, which
## a -s script can't see at compile time, so it is loaded once the tree runs.


func _initialize() -> void:
	root.size = Vector2i(640, 640)
	_start.call_deferred()


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	var runner: Node = load("res://tools/godot/void_animation_capture_runner.gd").new()
	runner.out_dir = args[0] if args.size() > 0 else "user://anim_capture"
	runner.only = args.slice(1)
	root.add_child(runner)
	# Any script error leaves the runner stuck; never leave a window behind.
	create_timer(280.0).timeout.connect(quit.bind(1))
