extends SceneTree
## Records weapon-contact cases (blade on flesh, on a raised shield, round
## the shield, a parry, fists, a wolf, a miss out of reach) as PNG frames
## for the PR GIFs. The swept blade is drawn as a fading trail (red while it
## hurts) and each contact point as a white dot, so the hitbox can be seen.
## Needs a window (headless renders nothing):
##
##   timeout 300 $GODOT_BIN --path . --fixed-fps 60 \
##     -s res://tools/godot/capture_weapon_contact.gd -- <out_dir> <case> [top]
##
## Frames land in <out_dir>/<case>/NNN.png (every 2nd frame, 30 fps). One
## case per process (re-creating the world in one run misplaces bodies).
## "top" looks straight down instead of from the front-right.


func _initialize() -> void:
	root.size = Vector2i(720, 540)
	_start.call_deferred()


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	var runner: Node = load("res://tools/godot/weapon_contact_capture_runner.gd").new()
	runner.out_dir = args[0] if args.size() > 0 else "user://contact_capture"
	runner.case_name = args[1] if args.size() > 1 else "sword_flesh"
	runner.top_down = args.size() > 2 and args[2] == "top"
	root.add_child(runner)
	# Any script error leaves the runner stuck; never leave a window behind.
	create_timer(100.0).timeout.connect(quit.bind(1))
