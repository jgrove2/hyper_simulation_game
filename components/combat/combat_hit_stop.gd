class_name CombatHitStop
extends Node
## Impact micro-freeze for one body: when its blow lands, or a blow lands on
## it, this body (and only this body) nearly stops for a few hundredths of a
## second, then carries on.
##
## While it runs [method get_time_scale] is the freeze's scale (0.02-0.05);
## otherwise 1. The Creature reads it every physics step and runs its own
## clock at it: animation (PixelModel.local_time_scale), attack timing,
## movement and root motion. Nothing global changes: no
## [member SceneTree.paused], no [member Engine.time_scale], so other bodies,
## physics, particles and the camera run on as normal.
##
## It counts down in unscaled game time, so a freeze lasts its length
## however slow it makes the body: its owner calls [method tick] with the
## real step at the end of each physics step (Creature does). A freeze that comes in while one runs
## only ever lengthens it (and keeps the deeper of the two scales).
## Attacker and victim each have one; HitData carries the length and scale
## so both freeze alike (MeleeAttackComponent.impact on the attacker,
## CombatReceiver on the victim).

signal freeze_started(duration: float, scale: float)
signal freeze_ended

## Parries freeze both sides a little longer than a plain hit.
const PARRY := 0.08
const PERFECT_PARRY := 0.12
## Default scale while frozen: 3% speed (not 0, so nothing divides by zero
## and a long freeze still creeps).
const DEFAULT_SCALE := 0.03

## Off = freeze() does nothing (accessibility option, tests that time things
## in steps).
@export var enabled: bool = true
## Longest freeze it allows, seconds (guards against stacking).
@export var max_duration: float = 0.15
## Lowest and highest scale a freeze may set.
@export_range(0.0, 1.0) var min_scale: float = 0.02
@export_range(0.0, 1.0) var max_scale: float = 0.05

## Seconds of freeze left (unscaled).
var time_left: float = 0.0
var _scale: float = 1.0


## Freezes this body for [param duration] seconds at [param scale] (clamped to
## [member min_scale]..[member max_scale]). Lengthens a running freeze, never
## shortens it.
func freeze(duration: float, scale: float = DEFAULT_SCALE) -> void:
	if not enabled or duration <= 0.0:
		return
	var length := minf(duration, max_duration)
	var clamped := clampf(scale, min_scale, max_scale)
	var was_active := is_active()
	if length > time_left:
		time_left = length
	_scale = minf(_scale, clamped) if was_active else clamped
	if not was_active:
		freeze_started.emit(time_left, _scale)


## Freezes [param attacker] and [param victim] alike (either may be null).
static func exchange(
	attacker: CombatHitStop, victim: CombatHitStop, duration: float, scale: float = DEFAULT_SCALE
) -> void:
	for stop: CombatHitStop in [attacker, victim]:
		if stop != null:
			stop.freeze(duration, scale)


func is_active() -> bool:
	return time_left > 0.0


## The body's clock speed now: the freeze's scale while frozen, else 1.
func get_time_scale() -> float:
	return _scale if is_active() else 1.0


## Ends any freeze at once (death, revive).
func clear() -> void:
	var was_active := is_active()
	time_left = 0.0
	_scale = 1.0
	if was_active:
		freeze_ended.emit()


## Counts the freeze down by [param delta] unscaled seconds.
func tick(delta: float) -> void:
	if not is_active():
		return
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		_scale = 1.0
		freeze_ended.emit()
