class_name MeleeAttackComponent
extends Node
## Turns an attack button into light and heavy swings. Shared by every human.
##
## Tap (release before [member hold_threshold]) = light attack: strikes
## almost at once. Hold past the threshold = heavy attack: it charges while
## the button stays down and strikes the moment it is released, at any point
## and after as long a hold as the wielder likes. Charge (0..1) reaches its
## max after the weapon's heavy_charge_time and then stays there; it scales
## the heavy hit (WeaponComponent.build_hit).
## Each press makes one attack. From the moment an attack starts until it
## recovers, facing is locked.
## Commitment and canceling: from the start of a light swing through the
## early recovery the blow is committed ([method is_committed]): the body
## holds still and presses don't cut in. A press then is buffered for
## [member buffer_time]; once the recovery reaches the weapon's
## cancel_window the rest of the recovery is skipped and the buffered press
## starts the next attack at once (light chains continue the combo; still
## held, it charges a heavy). A dodge can cancel there too
## ([method try_cancel_recovery]).
## The weapon's own contact deals the blow: when the attack clip reaches its
## active frames (CombatAnimator calls [method begin_active]) this asks
## WeaponComponent for the HitData (spending stamina) and makes the weapon
## live (HitboxComponent.begin_swing) until the frames end
## ([method end_active]) or the attack does. Every body the blade touches
## takes the hit once (HitboxComponent.contact_made). A swing whose frames
## never began goes live at the strike. With nothing to track (no weapon
## model or bones) the strike lands at once on everything within the
## weapon's hit_radius and hit_arc_degrees along the locked aim instead.
## Timings come from the active WeaponData and slow down when exhausted.
## A swing the target parries normally goes on into its recovery; a perfect
## parry cuts it (back to READY) and sends [signal stunned] with the hit's
## parry_stun_duration (the body passes it to its StunComponent).

signal attack_started(kind: WeaponComponent.AttackKind)
## Real seconds from now until the strike (after attack_started; slowed
## when exhausted). Lets effects time themselves to the strike. Only light
## attacks send it: a heavy strikes whenever the button is released.
signal strike_in(seconds: float)
## The strike moment (the clip's contact frame): [param targets] are the
## bodies the weapon has touched so far this swing (an area strike: all of them).
signal struck(kind: WeaponComponent.AttackKind, targets: Array[HurtboxComponent])
signal attack_finished
## The strike was parried (after struck). [param hit] tells whether perfectly.
signal parried(hit: HitData)
## A perfect parry knocked the wielder off balance for [param duration] seconds.
signal stunned(duration: float)
## The strike connected with [param targets] (not parried; a shield block
## counts). The attacker's CombatHitStop freezes on it.
signal impact(hit: HitData, targets: Array[HurtboxComponent])
## The recovery was cut short by a buffered press or a dodge.
signal recovery_canceled
## The recovery was cut short by a buffered attack press (before
## attack_finished): the next swing follows at once.
signal chained

enum Phase { READY, CHARGING, WINDUP, RECOVERY }

@export var weapon: WeaponComponent
@export var hitbox: HitboxComponent
@export var facing: FacingComponent
## Optional: slows attacks while exhausted.
@export var stamina: StaminaComponent
## Seconds the button must be held for a heavy attack.
@export var hold_threshold: float = 0.2
## Seconds a press made during a swing is remembered, waiting for the
## recovery's cancel window.
@export var buffer_time: float = 0.35
## Committed blows hold the body still (no walking out of a strike).
@export var lock_movement_while_committed: bool = true

var phase: Phase = Phase.READY
var kind: WeaponComponent.AttackKind = WeaponComponent.AttackKind.LIGHT
## Seconds spent in the current phase (scaled by attack speed).
var phase_time: float = 0.0
## Length of the current wind-up or recovery.
var phase_length: float = 0.0
## Heavy charge 0..1: grows while charging, kept at its strike value after.
var charge: float = 0.0
## A heavy was let go and is swinging (WeaponData.heavy_release_time) on
## its way to the strike: still the WINDUP phase, but no longer charging.
var releasing: bool = false

var _was_held: bool = false
## Seconds the buffered press has left (0 = none) and how long ago it came.
var _buffer_left: float = 0.0
var _buffer_age: float = 0.0
## This swing's hit once the weapon went live (null before, and for area strikes).
var _hit: HitData = null
## Bodies the live weapon has touched this swing.
var _touched: Array[HurtboxComponent] = []


## The attack clip reached its active frames: the weapon goes live (once
## per swing; not while a heavy is still being charged).
func begin_active() -> void:
	if not is_attacking() or _hit != null or is_charging_heavy():
		return
	_go_live()


## The active frames are over: the weapon stops hurting.
func end_active() -> void:
	if hitbox != null and _hit != null and hitbox.swing_hit == _hit:
		hitbox.end_swing()


## The weapon is live (a tracked swing is under way).
func is_live() -> bool:
	return hitbox != null and _hit != null and hitbox.swing_hit == _hit


func _go_live() -> bool:
	if hitbox == null or weapon == null or not hitbox.can_track():
		return false
	if not hitbox.contact_made.is_connected(_on_contact):
		hitbox.contact_made.connect(_on_contact)
	var hit := weapon.perform_attack(kind, charge)
	if hit == null:
		return false
	_hit = hit
	_touched.clear()
	hitbox.begin_swing(hit)
	return true


## The live weapon touched [param target].
func _on_contact(target: HurtboxComponent, hit: HitData, _dealt: float) -> void:
	if hit == null or hit != _hit:
		return
	_touched.append(target)
	if hit.parried:
		parried.emit(hit)
		if hit.perfect_parry:
			cancel()
			stunned.emit(hit.parry_stun_duration)
		return
	var targets: Array[HurtboxComponent] = [target]
	impact.emit(hit, targets)


func _end_live() -> void:
	end_active()
	_hit = null


func is_attacking() -> bool:
	return phase == Phase.WINDUP or phase == Phase.RECOVERY


func is_busy() -> bool:
	return phase != Phase.READY


func is_charging_heavy() -> bool:
	return phase == Phase.WINDUP and kind == WeaponComponent.AttackKind.HEAVY and not releasing


## The blow's momentum owns the body: a light wind-up and the strike, and
## the recovery until its cancel window. A heavy being charged is not
## committed (the wielder may still shuffle while winding up).
func is_committed() -> bool:
	if phase == Phase.WINDUP:
		return kind == WeaponComponent.AttackKind.LIGHT or releasing
	return phase == Phase.RECOVERY and not is_in_cancel_window()


## Late recovery: the next attack or a dodge may cut the rest short.
func is_in_cancel_window() -> bool:
	if phase != Phase.RECOVERY:
		return false
	var data := _data()
	var ratio := data.cancel_window if data != null else 1.0
	return phase_time >= phase_length * ratio


## A press is waiting for the cancel window.
func has_buffered_press() -> bool:
	return _buffer_left > 0.0


## Whether the body should hold still now (see [method is_committed]).
func holds_movement() -> bool:
	return lock_movement_while_committed and is_committed()


## Ends the recovery now if it is in its cancel window (a dodge calls this).
## Returns whether the wielder is free: true when nothing was under way too.
func try_cancel_recovery() -> bool:
	if phase == Phase.READY:
		return true
	if not is_in_cancel_window():
		return false
	_buffer_left = 0.0
	recovery_canceled.emit()
	_finish()
	return true


## Animation speed for the swing: a charging heavy stretches the opening
## frames of the light swing over the charge time and holds the pose once
## fully charged; everything else plays at normal speed.
func get_animation_speed() -> float:
	var speed := _speed_multiplier()
	var data := _data()
	if is_charging_heavy() and data != null:
		if charge >= 1.0:
			return 0.0
		return speed * data.light_strike_time / maxf(data.heavy_charge_time, 0.001)
	return speed


## Advance by [param delta] seconds with the attack button [param held].
func update(held: bool, delta: float) -> void:
	var pressed := held and not _was_held
	_was_held = held
	if is_attacking():
		_update_buffer(pressed, delta)
	match phase:
		Phase.READY:
			if pressed and _data() != null:
				phase = Phase.CHARGING
				phase_time = 0.0
		Phase.CHARGING:
			phase_time += delta
			if not held:
				_start(WeaponComponent.AttackKind.LIGHT)
			elif phase_time >= hold_threshold:
				_start(WeaponComponent.AttackKind.HEAVY)
		Phase.WINDUP:
			phase_time += delta * _speed_multiplier()
			if releasing:
				if phase_time >= phase_length:
					_strike()
			elif kind == WeaponComponent.AttackKind.HEAVY:
				charge = clampf(phase_time / maxf(phase_length, 0.001), 0.0, 1.0)
				if not held:
					_release()
			elif phase_time >= phase_length:
				_strike()
		Phase.RECOVERY:
			phase_time += delta * _speed_multiplier()
			if has_buffered_press() and is_in_cancel_window():
				_chain(held)
			elif phase_time >= phase_length:
				_finish()


## Remembers a press made mid-swing for [member buffer_time].
func _update_buffer(pressed: bool, delta: float) -> void:
	if pressed:
		_buffer_left = buffer_time
		_buffer_age = 0.0
	elif _buffer_left > 0.0:
		_buffer_left = maxf(_buffer_left - delta, 0.0)
		_buffer_age += delta


## The buffered press cancels the rest of the recovery: the swing ends and
## the press starts over as a fresh one (a tap already let go is a light
## attack on the next step; still held, it charges towards a heavy).
func _chain(held: bool) -> void:
	var age := _buffer_age
	_buffer_left = 0.0
	recovery_canceled.emit()
	chained.emit()
	_finish()
	if _data() == null:
		return
	phase = Phase.CHARGING
	phase_time = age if held else 0.0


## Drops whatever attack is in progress (death, stagger) without striking.
func cancel() -> void:
	_buffer_left = 0.0
	_end_live()
	if phase == Phase.READY:
		return
	var was_attacking := is_attacking()
	releasing = false
	phase = Phase.READY
	phase_time = 0.0
	if facing != null:
		facing.locked = false
	if was_attacking:
		attack_finished.emit()


func _data() -> WeaponData:
	return weapon.get_active_weapon() if weapon != null else null


func _speed_multiplier() -> float:
	return stamina.get_attack_speed_multiplier() if stamina != null else 1.0


func _start(new_kind: WeaponComponent.AttackKind) -> void:
	var data := _data()
	_end_live()
	kind = new_kind
	phase = Phase.WINDUP
	phase_time = 0.0
	releasing = false
	var heavy := kind == WeaponComponent.AttackKind.HEAVY
	phase_length = data.heavy_charge_time if heavy else data.light_strike_time
	charge = 1.0 if heavy and phase_length <= 0.0 else 0.0
	if facing != null:
		facing.locked = true
	attack_started.emit(kind)
	if heavy:
		return
	strike_in.emit(phase_length / maxf(_speed_multiplier(), 0.001))
	if phase_length <= 0.0:
		_strike()


## A charged heavy was let go: swing for the weapon's heavy_release_time,
## then strike (at once when it is 0).
func _release() -> void:
	var data := _data()
	var swing := data.heavy_release_time if data != null else 0.0
	if swing <= 0.0:
		_strike()
		return
	releasing = true
	phase_time = 0.0
	phase_length = swing
	strike_in.emit(swing / maxf(_speed_multiplier(), 0.001))


func _strike() -> void:
	releasing = false
	var data := _data()
	var tracked := _hit != null or _go_live()
	if phase != Phase.WINDUP:
		return  # Going live met a perfect parry: the swing is over.
	if tracked:
		var touched: Array[HurtboxComponent] = _touched.duplicate()
		struck.emit(kind, touched)
		_enter_recovery(data)
		return
	# Nothing to track: an area strike, everything in reach at once.
	var hit := weapon.perform_attack(kind, charge)
	var direction := facing.aim_vector if facing != null else Vector3.FORWARD
	var targets: Array[HurtboxComponent] = []
	if hitbox != null and data != null:
		targets = hitbox.strike(hit, direction, data.hit_radius, data.hit_arc_degrees)
	struck.emit(kind, targets)
	if hit != null and not hit.parried and not targets.is_empty():
		impact.emit(hit, targets)
	_enter_recovery(data)
	if hit != null and hit.parried:
		parried.emit(hit)
		if hit.perfect_parry:
			cancel()
			stunned.emit(hit.parry_stun_duration)


func _enter_recovery(data: WeaponData) -> void:
	phase = Phase.RECOVERY
	phase_time = 0.0
	phase_length = (
		data.heavy_recovery if kind == WeaponComponent.AttackKind.HEAVY else data.light_recovery
	)


func _finish() -> void:
	_end_live()
	phase = Phase.READY
	phase_time = 0.0
	if facing != null:
		facing.locked = false
	attack_finished.emit()
