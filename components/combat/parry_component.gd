class_name ParryComponent
extends Node
## Parrying: a press of the block button turns a hit from the front aside.
## Shared by every VoidCreature (player and NPCs), so both sides parry by the
## same rules.
##
## The body calls [method update] each step with whether the block button is
## down and whether a parry is allowed now. A press (the button going down)
## while allowed calls [method try_parry], which opens the parry window;
## holding opens nothing more, and a press while not allowed is lost: the
## button has to be let go and pressed again.
##   READY -> WINDOW (the weapon's parry window, counted from the press)
##         -> RECOVERY (parry_recovery: open to hits, can't attack or parry)
##         -> READY
## A hit that arrives in the window from inside parry_arc_degrees of the aim
## is parried ([method try_deflect], asked by HurtboxComponent before
## anything else): inside perfect_parry_window it is a perfect parry. Heavy
## hits can only be parried perfectly, and PERFECT_ONLY weapons (fists) only
## parry perfectly. A parry skips the recovery and goes straight to READY.
## Only hits whose source is a Node3D can be parried.
## With a shield the press opens the same window; after it the hold is a
## normal block (OffHandComponent).

signal parry_started
## The window closed without a parry: recovery begins.
signal recovery_started
signal parried(hit: HitData, perfect: bool)

enum Phase { READY, WINDOW, RECOVERY }

@export var weapon: WeaponComponent
@export var facing: FacingComponent
## Where the parry arc is measured from.
@export var wielder: Node3D

var phase: Phase = Phase.READY
## Seconds since the press (WINDOW) or since the window closed (RECOVERY).
var phase_time: float = 0.0

var _was_held: bool = false


func is_ready() -> bool:
	return phase == Phase.READY


func is_window_open() -> bool:
	return phase == Phase.WINDOW


func is_recovering() -> bool:
	return phase == Phase.RECOVERY


## In the window or its recovery (no attacking meanwhile).
func is_busy() -> bool:
	return phase != Phase.READY


## Seconds the window stays open: the parry window, or only the perfect
## window for weapons that can only parry perfectly.
func get_window_length() -> float:
	var data := _data()
	if data == null:
		return 0.0
	if data.parry_mode == WeaponData.ParryMode.PERFECT_ONLY:
		return data.perfect_parry_window
	return maxf(data.parry_window, data.perfect_parry_window)


## Advances by [param delta] seconds with the block button [param held]. The
## press edge tries to parry when [param allowed].
func update(held: bool, delta: float, allowed: bool = true) -> void:
	var pressed := held and not _was_held
	_was_held = held
	match phase:
		Phase.WINDOW:
			phase_time += delta
			if phase_time > get_window_length():
				_start_recovery()
		Phase.RECOVERY:
			phase_time += delta
			var data := _data()
			if data == null or phase_time >= data.parry_recovery:
				phase = Phase.READY
				phase_time = 0.0
	if pressed and allowed:
		try_parry()


## Opens the parry window. Ignored unless READY. Returns whether it opened.
func try_parry() -> bool:
	if phase != Phase.READY or _data() == null:
		return false
	phase = Phase.WINDOW
	phase_time = 0.0
	parry_started.emit()
	return true


## Whether [param hit] is parried now. When it is, marks the hit (parried,
## perfect_parry, parry_stun_duration), ends the window without recovery and
## returns true.
func try_deflect(hit: HitData) -> bool:
	if phase != Phase.WINDOW or hit == null or not (hit.source is Node3D) or wielder == null:
		return false
	var data := _data()
	if data == null:
		return false
	var aim := facing.aim_vector if facing != null else Vector3.FORWARD
	if not HitboxComponent.is_in_arc(
		wielder.global_position, aim, (hit.source as Node3D).global_position, data.parry_arc_degrees
	):
		return false
	var perfect := phase_time <= data.perfect_parry_window
	if not perfect and (hit.is_heavy or data.parry_mode == WeaponData.ParryMode.PERFECT_ONLY):
		return false
	hit.parried = true
	hit.perfect_parry = perfect
	hit.parry_stun_duration = data.perfect_parry_stun_duration if perfect else 0.0
	phase = Phase.READY
	phase_time = 0.0
	parried.emit(hit, perfect)
	return true


## Drops the window and any recovery (stun, death, weapon change).
func cancel() -> void:
	phase = Phase.READY
	phase_time = 0.0


func _start_recovery() -> void:
	phase = Phase.RECOVERY
	phase_time = 0.0
	recovery_started.emit()
	var data := _data()
	if data == null or data.parry_recovery <= 0.0:
		phase = Phase.READY


func _data() -> WeaponData:
	return weapon.get_active_weapon() if weapon != null else null
