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
## Each press makes one attack; no combos. From the moment an attack starts
## until it recovers, facing is locked (the wielder can move but not turn).
## The strike asks WeaponComponent for the HitData (spending stamina) and
## the HitboxComponent to land it along the locked aim.
## Timings come from the active WeaponData and slow down when exhausted.
## A swing the target parries normally goes on into its recovery; a perfect
## parry cuts it (back to READY) and sends [signal stunned] with the hit's
## parry_stun_duration (the body passes it to its StunComponent).

signal attack_started(kind: WeaponComponent.AttackKind)
## Real seconds from now until the strike (after attack_started; slowed
## when exhausted). Lets effects time themselves to the strike. Only light
## attacks send it: a heavy strikes whenever the button is released.
signal strike_in(seconds: float)
signal struck(kind: WeaponComponent.AttackKind, targets: Array[HurtboxComponent])
signal attack_finished
## The strike was parried (after struck). [param hit] tells whether perfectly.
signal parried(hit: HitData)
## A perfect parry knocked the wielder off balance for [param duration] seconds.
signal stunned(duration: float)

enum Phase { READY, CHARGING, WINDUP, RECOVERY }

@export var weapon: WeaponComponent
@export var hitbox: HitboxComponent
@export var facing: FacingComponent
## Optional: slows attacks while exhausted.
@export var stamina: StaminaComponent
## Seconds the button must be held for a heavy attack.
@export var hold_threshold: float = 0.2

var phase: Phase = Phase.READY
var kind: WeaponComponent.AttackKind = WeaponComponent.AttackKind.LIGHT
## Seconds spent in the current phase (scaled by attack speed).
var phase_time: float = 0.0
## Length of the current wind-up or recovery.
var phase_length: float = 0.0
## Heavy charge 0..1: grows while charging, kept at its strike value after.
var charge: float = 0.0

var _was_held: bool = false


func is_attacking() -> bool:
	return phase == Phase.WINDUP or phase == Phase.RECOVERY


func is_busy() -> bool:
	return phase != Phase.READY


func is_charging_heavy() -> bool:
	return phase == Phase.WINDUP and kind == WeaponComponent.AttackKind.HEAVY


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
			if kind == WeaponComponent.AttackKind.HEAVY:
				charge = clampf(phase_time / maxf(phase_length, 0.001), 0.0, 1.0)
				if not held:
					_strike()
			elif phase_time >= phase_length:
				_strike()
		Phase.RECOVERY:
			phase_time += delta * _speed_multiplier()
			if phase_time >= phase_length:
				_finish()


## Drops whatever attack is in progress (death, stagger) without striking.
func cancel() -> void:
	if phase == Phase.READY:
		return
	var was_attacking := is_attacking()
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
	kind = new_kind
	phase = Phase.WINDUP
	phase_time = 0.0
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


func _strike() -> void:
	var data := _data()
	var hit := weapon.perform_attack(kind, charge)
	var direction := facing.aim_vector if facing != null else Vector3.FORWARD
	var targets: Array[HurtboxComponent] = []
	if hitbox != null and data != null:
		targets = hitbox.strike(hit, direction, data.hit_radius, data.hit_arc_degrees)
	struck.emit(kind, targets)
	phase = Phase.RECOVERY
	phase_time = 0.0
	phase_length = (
		data.heavy_recovery if kind == WeaponComponent.AttackKind.HEAVY else data.light_recovery
	)
	if hit != null and hit.parried:
		parried.emit(hit)
		if hit.perfect_parry:
			cancel()
			stunned.emit(hit.parry_stun_duration)


func _finish() -> void:
	phase = Phase.READY
	phase_time = 0.0
	if facing != null:
		facing.locked = false
	attack_finished.emit()
