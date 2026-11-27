class_name MeleeAttackComponent
extends Node
## Turns an attack button into light and heavy swings. Shared by every human.
##
## Tap (release before [member hold_threshold]) = light attack: strikes
## almost at once. Hold past the threshold = heavy attack: winds up, then
## strikes when the wind-up ends, whether or not the button is still held.
## Each press makes one attack; no combos. From the moment an attack starts
## until it recovers, facing is locked (the wielder can move but not turn).
## The strike asks WeaponComponent for the HitData (spending stamina) and
## the HitboxComponent to land it along the locked aim.
## Timings come from the active WeaponData and slow down when exhausted.

signal attack_started(kind: WeaponComponent.AttackKind)
## Real seconds from now until the strike (after attack_started; slowed
## when exhausted). Lets effects time themselves to the strike.
signal strike_in(seconds: float)
signal struck(kind: WeaponComponent.AttackKind, targets: Array[HurtboxComponent])
signal attack_finished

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

var _was_held: bool = false


func is_attacking() -> bool:
	return phase == Phase.WINDUP or phase == Phase.RECOVERY


func is_busy() -> bool:
	return phase != Phase.READY


## Animation speed for the swing: heavy wind-ups stretch the opening frames
## of the light swing, everything else plays at normal speed.
func get_animation_speed() -> float:
	var speed := _speed_multiplier()
	var data := _data()
	if phase == Phase.WINDUP and kind == WeaponComponent.AttackKind.HEAVY and data != null:
		return speed * data.light_strike_time / maxf(data.heavy_windup, 0.001)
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
			if phase_time >= phase_length:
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
	phase_length = data.heavy_windup if kind == WeaponComponent.AttackKind.HEAVY else data.light_strike_time
	if facing != null:
		facing.locked = true
	attack_started.emit(kind)
	strike_in.emit(phase_length / maxf(_speed_multiplier(), 0.001))
	if phase_length <= 0.0:
		_strike()


func _strike() -> void:
	var data := _data()
	var hit := weapon.perform_attack(kind)
	var direction := facing.aim_vector if facing != null else Vector3.FORWARD
	var targets: Array[HurtboxComponent] = []
	if hitbox != null and data != null:
		targets = hitbox.strike(hit, direction, data.hit_radius, data.hit_arc_degrees)
	struck.emit(kind, targets)
	phase = Phase.RECOVERY
	phase_time = 0.0
	phase_length = data.heavy_recovery if kind == WeaponComponent.AttackKind.HEAVY else data.light_recovery


func _finish() -> void:
	phase = Phase.READY
	phase_time = 0.0
	if facing != null:
		facing.locked = false
	attack_finished.emit()
