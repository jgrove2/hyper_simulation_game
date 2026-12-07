extends Node
## Records the lock-on in the zoo for the PR GIF: the player walks into an
## arena with several live enemies, locks on, strafes round the target,
## swings, taps through the others and holds the button to let go. Needs a
## window (headless renders nothing). Run as a scene (not with -s) so the
## autoloads the game needs exist:
##
##   timeout 200 $GODOT_BIN --path . --fixed-fps 60 \
##     res://tools/godot/lock_on_capture.tscn -- <out_dir> <wolves|voids>
##
## Frames land in <out_dir>/<case>/NNN.png (every 2nd frame, 30 fps). The
## player can't die (huge health), so the enemies' AI stays on.

const GAME := "res://game/game.tscn"
const SWORD := "res://items/weapons/generic_sword.tres"

var _out := "user://lock_on_capture"
var _case := "wolves"
var _game: Game
var _frame := 0
var _saved := 0


func _ready() -> void:
	get_window().size = Vector2i(960, 540)
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	if args.size() > 1:
		_case = args[1]
	get_tree().create_timer(150.0).timeout.connect(get_tree().quit.bind(1))
	_run.call_deferred()


func _run() -> void:
	_out = _out.path_join(_case)
	DirAccess.make_dir_recursive_absolute(_out)
	_game = load(GAME).instantiate()
	add_child(_game)
	await _wait(5)
	var player := _game.player
	player.health.max_health = 100000.0
	player.health.reset()
	player.weapon.equip(load(SWORD))
	player.weapon_visual.draw(false)
	var arena: Node3D
	var toward := Vector3.FORWARD
	if _case == "voids":
		arena = _game.world.get_node("Arenas/Arena01")
		var spawner := _game.world.get_node("%VoidPackSpawner") as Spawner
		spawner.spawn()
		spawner.spawn()
	else:
		arena = _game.world.get_node("Arenas/Arena02")
	# Stand at the arena's south edge looking in.
	player.global_position = arena.global_position + Vector3(0, 0.1, 6.5)
	_game.camera_rig.yaw = FacingComponent.yaw_of(toward)
	_game.camera_rig.snap_to_target()
	_game.camera_rig.target_zoom = 7.0
	_game.camera_rig.zoom_distance = 7.0
	var brain := player.controller as PlayerController
	await _record(40)
	await _tap()  # lock on
	brain.move_override = Vector2(1, 0)  # strafe round the target
	await _record(70)
	brain.move_override = Vector2.ZERO
	await _swing(brain)
	await _tap()  # next
	brain.move_override = Vector2(-1, 0)
	await _record(50)
	brain.move_override = Vector2.ZERO
	await _swing(brain)
	await _tap()  # next
	await _record(50)
	await _tap()  # next (round again)
	await _record(40)
	# Hold to let go.
	Input.action_press(&"lock_on")
	await _record(36)
	Input.action_release(&"lock_on")
	brain.move_override = Vector2(0, 1)
	await _record(40)
	print("saved %d frames to %s" % [_saved, _out])
	get_tree().quit()


func _tap() -> void:
	Input.action_press(&"lock_on")
	await _record(3)
	Input.action_release(&"lock_on")
	await _record(1)


func _swing(brain: PlayerController) -> void:
	for i in 2:
		brain.attack_override = true
		await _record(3)
		brain.attack_override = false
		await _record(30)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


## Runs [param frames] frames and saves every 2nd one.
func _record(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
		_frame += 1
		if _frame % 2 == 0:
			await RenderingServer.frame_post_draw
			var path := _out.path_join("%03d.png" % _saved)
			get_viewport().get_texture().get_image().save_png(path)
			_saved += 1
