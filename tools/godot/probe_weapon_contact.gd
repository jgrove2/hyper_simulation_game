extends SceneTree
## Measures where each weapon's blade really goes in its attacks and which
## distances it connects at (weapon-contact hitboxes). Runs headless:
##
##   timeout 300 $GODOT_BIN --headless --path . --fixed-fps 60 \
##     -s res://tools/godot/probe_weapon_contact.gd -- <weapon> [distance ...]
##
## <weapon>: sword, dagger, spear, halberd, longsword or fists. Per attack, prints the blade's
## furthest reach (metres from the attacker, flat) and turn (degrees either
## side of the aim) over its active frames, and per distance whether a
## victim straight ahead was hit, where and how high.


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var runner: Node = load("res://tools/godot/weapon_contact_probe_runner.gd").new()
	runner.args = OS.get_cmdline_user_args()
	root.add_child(runner)
	create_timer(280.0).timeout.connect(quit.bind(1))
