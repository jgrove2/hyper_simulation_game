class_name HitPause
extends RefCounted
## A split-second slow-down of the whole game that gives a parry weight.
##
## Slows Engine.time_scale to [constant SCALE] and puts it back after the
## given real seconds (a timer that ignores the time scale). A pause already
## running is only ever lengthened. It leaves the time scale alone when
## something else has changed it, and puts it back only if it is still its
## own value.

const PARRY := 0.06
const PERFECT_PARRY := 0.1
## Game speed during the pause.
const SCALE := 0.05

## Off = trigger does nothing (tests that time things in real frames).
static var enabled: bool = true

## Real time (msec) the running pause ends at; 0 = none.
static var _until_msec: int = 0
## Counts pauses; only the timer of the latest one ends it.
static var _pause_id: int = 0


static func trigger(tree: SceneTree, seconds: float) -> void:
	if not enabled or tree == null or seconds <= 0.0:
		return
	var running := _until_msec > 0
	if not running and not is_equal_approx(Engine.time_scale, 1.0):
		return
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	if until <= _until_msec:
		return
	_until_msec = until
	_pause_id += 1
	Engine.time_scale = SCALE
	tree.create_timer(seconds, true, false, true).timeout.connect(_end.bind(_pause_id))


static func is_active() -> bool:
	return _until_msec > 0


static func _end(pause_id: int) -> void:
	# A later, longer pause has its own timer. (Comparing clocks instead left
	# the game slowed for good when a timer fired a frame early.)
	if _until_msec == 0 or pause_id != _pause_id:
		return
	_until_msec = 0
	if is_equal_approx(Engine.time_scale, SCALE):
		Engine.time_scale = 1.0
