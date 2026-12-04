class_name CombatAnimator
extends Node
## Plays attack and hit-reaction clips on a PixelModel, timed to combat.
##
## Each attack takes the next AttackAnimation from the active weapon (light
## attacks in order, the heavy on its own) and plays it from its start_time.
## Playback speed is set every frame from MeleeAttackComponent's phase so the
## clip's contact_time lands on the strike:
##   light wind-up  start..contact over light_strike_time
##   heavy charge   start..hold over heavy_charge_time, then holds
##   recovery       (heavy: hold..contact fast), contact..end over the recovery
## Exhaustion slows all of it the way it slows the attack. Taking a hit while
## not attacking plays a hit reaction.
## A parry press without a shield plays [member parry_clip]: the guard pose
## is reached by the end of the perfect window, held through the window and
## blended out in the recovery (a parry plays the rest of the clip). A stun
## (any cause) plays [member stun_clip] and holds its stagger pose until the
## stun ends; a broken guard plays the heavy hit reaction first. Animation
## only; hits are decided by the attack, parry and hitbox components.

## The attack clip that plays now; null when it ends.
signal animation_changed(animation: AttackAnimation)

@export var model: PixelModel
@export var weapon: WeaponComponent
@export var attack: MeleeAttackComponent
@export var hurtbox: HurtboxComponent
## Optional: hits it blocks get no hit reaction.
@export var off_hand: OffHandComponent
## Optional: parry presses raise the guard.
@export var parry: ParryComponent
## Optional: stuns show the stagger.
@export var stun: StunComponent
## Seconds without attacking after which light attacks start from the first.
@export var combo_reset_time: float = 1.0
@export var hit_light_clip: StringName = &"hit_light"
@export var hit_heavy_clip: StringName = &"hit_heavy"
## Playback speed of hit reactions (the clips are slow for game use).
@export var hit_reaction_speed: float = 1.6
## Guard raised by a parry press without a shield.
@export var parry_clip: StringName = &"sword_block"
## Seconds into parry_clip where the guard is fully up.
@export var parry_guard_time: float = 0.15
## Playback speed of the rest of parry_clip after a parry.
@export var parry_follow_speed: float = 2.0
## Knocked off balance by a stun; its stagger pose is held while it lasts.
@export var stun_clip: StringName = &"hit_knockback"
## Seconds into stun_clip where the stagger pose is held.
@export var stagger_time: float = 0.75
## Seconds the model's spine weight takes to reach an attack's
## AttackAnimation.spine_weight, and to go back after it.
@export var spine_blend_time: float = 0.15

## The attack clip playing now (null when none).
var current: AttackAnimation
## Index of the next light attack.
var light_index: int = 0

var _kind: WeaponComponent.AttackKind = WeaponComponent.AttackKind.LIGHT
var _serial: int = 0
var _idle_time: float = INF
var _recovery_time: float = 0.0
## The hands were closed for a punch and must open when it ends.
var _bare_fists: bool = false
## The model's own action_spine_weight while an attack overrides it (NAN = none).
var _model_spine_weight: float = NAN
## The parry guard clip's play id (0 = none); whether it holds the guard.
var _parry_serial: int = 0
var _parry_holding: bool = false
## The stun clip's play id (0 = none), and whether it is the guard-break
## flinch that leads into the stagger.
var _stun_serial: int = 0
var _stun_flinch: bool = false
## The guard just broke: the stun that follows starts with a heavy flinch.
var _guard_broke: bool = false


static func get_hold_time(anim: AttackAnimation) -> float:
	return anim.hold_time if anim.hold_time > 0.0 else anim.contact_time


func _ready() -> void:
	if attack != null:
		attack.attack_started.connect(_on_attack_started)
		attack.struck.connect(_on_struck)
		attack.attack_finished.connect(_on_attack_finished)
	if hurtbox != null:
		hurtbox.hit_received.connect(_on_hit_received)
	if parry != null:
		parry.parry_started.connect(_on_parry_started)
		parry.recovery_started.connect(_on_parry_recovery)
		parry.parried.connect(_on_parried)
	if stun != null:
		stun.stun_started.connect(_on_stun_started)
		stun.stun_ended.connect(_on_stun_ended)
	if off_hand != null:
		off_hand.guard_broken.connect(func(_hit: HitData) -> void: _guard_broke = true)


func _process(delta: float) -> void:
	if attack == null or not attack.is_busy():
		_idle_time += delta
	_update_spine_weight(delta)
	_update_parry_guard()
	_update_stagger()
	if not is_playing():
		return
	var speed := get_clip_speed()
	model.set_action_speed(speed)
	if attack.phase == MeleeAttackComponent.Phase.RECOVERY:
		_recovery_time += delta
	if model.get_action_time() >= current.end_time:
		_stop()


func is_playing() -> bool:
	return current != null and model != null and model.get_action_serial() == _serial


## Playback speed the current attack clip should run at now.
func get_clip_speed() -> float:
	if current == null or attack == null:
		return 1.0
	var data := weapon.get_active_weapon()
	var time := model.get_action_time()
	var pace := attack.stamina.get_attack_speed_multiplier() if attack.stamina != null else 1.0
	var heavy := _kind == WeaponComponent.AttackKind.HEAVY
	match attack.phase:
		MeleeAttackComponent.Phase.WINDUP:
			if heavy:
				var hold := get_hold_time(current)
				if time >= hold:
					return 0.0
				return pace * (hold - current.start_time) / maxf(data.heavy_charge_time, 0.001)
			return (
				pace
				* (current.contact_time - current.start_time)
				/ maxf(data.light_strike_time, 0.001)
			)
		MeleeAttackComponent.Phase.RECOVERY:
			if time < current.contact_time:
				return current.release_speed
			var recovery := data.heavy_recovery if heavy else data.light_recovery
			# Whatever recovery time is left carries the follow-through.
			var left := maxf(recovery - _recovery_time / maxf(pace, 0.001), 0.05)
			return pace * maxf(current.end_time - time, 0.0) / left
	return 1.0


func is_parry_guard_playing() -> bool:
	return _parry_serial != 0 and model != null and model.get_action_serial() == _parry_serial


func is_stagger_playing() -> bool:
	return _stun_serial != 0 and model != null and model.get_action_serial() == _stun_serial


## Eases the model's spine weight to the playing attack's, and back to its
## own once no attack overrides it.
func _update_spine_weight(delta: float) -> void:
	if model == null or is_nan(_model_spine_weight):
		return
	var target := _model_spine_weight
	if is_playing() and current.spine_weight >= 0.0:
		target = current.spine_weight
	model.action_spine_weight = move_toward(
		model.action_spine_weight, target, delta / maxf(spine_blend_time, 0.001)
	)
	if not is_playing() and model.action_spine_weight == _model_spine_weight:
		_model_spine_weight = NAN


func _on_attack_started(kind: WeaponComponent.AttackKind) -> void:
	_kind = kind
	_set_bare_fists(true)
	_recovery_time = 0.0
	current = null
	var data := weapon.get_active_weapon() if weapon != null else null
	if data != null:
		if kind == WeaponComponent.AttackKind.HEAVY:
			current = data.heavy_attack
		elif not data.light_attacks.is_empty():
			if _idle_time > combo_reset_time:
				light_index = 0
			current = data.light_attacks[light_index % data.light_attacks.size()]
			light_index += 1
	_idle_time = 0.0
	if current == null or model == null or not model.has_action(current.clip):
		current = null
		animation_changed.emit(null)
		return
	if current.spine_weight >= 0.0 and is_nan(_model_spine_weight):
		_model_spine_weight = model.action_spine_weight
	_serial = model.play_action(current.clip, current.start_time, 0.0, false, 0.08, 0.2)
	if current.body_weight >= 0.0:
		model.set_action_body_weight(current.body_weight)
	model.set_action_speed(get_clip_speed())
	animation_changed.emit(current)


func _on_struck(_kind: WeaponComponent.AttackKind, _targets: Array[HurtboxComponent]) -> void:
	_recovery_time = 0.0


func _on_attack_finished() -> void:
	_set_bare_fists(false)
	_stop()


func _stop() -> void:
	if is_playing():
		model.stop_action()
	current = null
	animation_changed.emit(null)


func _on_hit_received(hit: HitData, _damage: float) -> void:
	if model == null or (attack != null and attack.is_busy()):
		return
	if hit != null and hit.blocked:
		return
	# The stagger already shows it.
	if stun != null and stun.is_stunned():
		return
	var clip := hit_heavy_clip if hit != null and hit.is_heavy else hit_light_clip
	if model.has_action(clip):
		model.play_action(clip, 0.0, hit_reaction_speed, false, 0.05, 0.2)


## Punching with no weapon model: both hands close for the attack.
func _set_bare_fists(closed: bool) -> void:
	if model == null or weapon == null:
		return
	if not closed and not _bare_fists:
		return
	_bare_fists = false
	# With a weapon model equipped, even mid-punch, WeaponVisualComponent
	# decides whether the hands are closed.
	var data := weapon.get_active_weapon()
	if data != null and data.model_scene != null:
		return
	_bare_fists = closed
	model.set_fist(&"Left", closed)
	model.set_fist(&"Right", closed)


func _on_parry_started() -> void:
	# A raised shield shows its own guard (ShieldVisualComponent).
	if (
		model == null
		or (off_hand != null and off_hand.shield != null)
		or not model.has_action(parry_clip)
	):
		return
	var data := weapon.get_active_weapon() if weapon != null else null
	var rise := data.perfect_parry_window if data != null else 0.1
	_parry_serial = model.play_action(
		parry_clip, 0.0, parry_guard_time / maxf(rise, 0.01), false, 0.05, 0.2
	)
	_parry_holding = true


## Holds the guard pose once it is up, while the window is open.
func _update_parry_guard() -> void:
	if not _parry_holding or not is_parry_guard_playing():
		return
	if model.get_action_time() >= parry_guard_time:
		model.set_action_speed(0.0)


func _on_parry_recovery() -> void:
	_parry_holding = false
	if is_parry_guard_playing():
		model.stop_action()
	_parry_serial = 0


func _on_parried(_hit: HitData, _perfect: bool) -> void:
	_parry_holding = false
	if is_parry_guard_playing():
		model.set_action_speed(parry_follow_speed)


func _on_stun_started(_duration: float) -> void:
	var broke := _guard_broke
	_guard_broke = false
	if model == null or is_stagger_playing():
		return
	current = null
	_parry_holding = false
	_parry_serial = 0
	if broke and model.has_action(hit_heavy_clip):
		_stun_serial = model.play_action(hit_heavy_clip, 0.0, hit_reaction_speed, false, 0.05, 0.2)
		_stun_flinch = true
	elif model.has_action(stun_clip):
		_stun_serial = model.play_action(stun_clip, 0.0, 1.0, false, 0.05, 0.25)
		_stun_flinch = false
	else:
		_stun_serial = 0


## Flinch (guard break) -> stagger clip -> held stagger pose.
func _update_stagger() -> void:
	if not is_stagger_playing():
		return
	var time := model.get_action_time()
	if _stun_flinch:
		var flinch_end := model.get_action_length(hit_heavy_clip) / 2.0
		if time >= flinch_end and model.has_action(stun_clip):
			_stun_flinch = false
			_stun_serial = model.play_action(stun_clip, stagger_time, 0.0, false, 0.15, 0.25)
	elif time >= stagger_time:
		model.set_action_speed(0.0)


func _on_stun_ended() -> void:
	if is_stagger_playing():
		model.stop_action()
	_stun_serial = 0
	_stun_flinch = false
