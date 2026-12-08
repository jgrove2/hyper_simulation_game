class_name CombatAnimator
extends Node
## Plays attack and hit-reaction clips on a PixelModel, timed to combat.
##
## Each attack takes the next AttackAnimation from the active weapon (light
## attacks in order, the heavy on its own) and plays it from its start_time.
## Every frame AttackTimingWarper says where in the clip the swing should be
## for MeleeAttackComponent's phase, and the clip is played there, so the
## clip's contact_time lands on the strike:
##   light wind-up  anticipation (with a short hold) then the strike crushed
##                  into 1-3 frames, over light_strike_time
##   heavy charge   start..hold over heavy_charge_time, then holds; a timed
##                  release runs from the current pose to contact
##   recovery       contact..end over the recovery, quick then settling
## Exhaustion slows all of it the way it slows the attack, and a hit-stop
## freezes it with the body (the model's local_time_scale). Hit reactions
## are CombatReceiver's.
## A parry press without a shield plays [member parry_clip]: the guard pose
## is reached by the end of the perfect window, held through the window and
## blended out in the recovery (a parry plays the rest of the clip). A stun
## (any cause) plays [member stun_clip] and holds its stagger pose until the
## stun ends; a broken guard plays the heavy hit reaction first.
## The clip also marks the weapon's active frames (AttackAnimation
## active_start/active_end): reaching them calls
## MeleeAttackComponent.begin_active, leaving them end_active. What the
## blade touches meanwhile is decided by the hitbox, parry and hurtbox
## components.

## The attack clip that plays now; null when it ends.
signal animation_changed(animation: AttackAnimation)

## Seconds an attack clip blends in and out over the locomotion.
const ACTION_FADE_IN := 0.08
const ACTION_FADE_OUT := 0.2

@export var model: PixelModel
@export var weapon: WeaponComponent
@export var attack: MeleeAttackComponent
## Optional: hits it blocks get no hit reaction.
@export var off_hand: OffHandComponent
## Optional: parry presses raise the guard.
@export var parry: ParryComponent
## Optional: stuns show the stagger.
@export var stun: StunComponent
## Seconds without attacking after which light attacks start from the first.
@export var combo_reset_time: float = 1.0
## Flinch played when the guard breaks, before the stagger.
@export var hit_heavy_clip: StringName = &"hit_heavy"
## Playback speed of that flinch (the clip is slow for game use).
@export var hit_reaction_speed: float = 1.6
## Guard raised by a parry press without a shield.
@export var parry_clip: StringName = &"sword_block"
## Seconds into parry_clip where the guard is fully up.
@export var parry_guard_time: float = 0.15
## Playback speed of the rest of parry_clip after a parry.
@export var parry_follow_speed: float = 2.0
## Knocked off balance by a stun; its stagger pose is held while it lasts.
@export var stun_clip: StringName = &"stun_wobble"
## Seconds into stun_clip where the stagger pose is held (stun_wobble
## sways for 3.6 s, longer than any stun, so it is only held when a guard
## break jumps to it).
@export var stagger_time: float = 3.5
## Seconds the model's spine weight takes to reach an attack's
## AttackAnimation.spine_weight, and to go back after it.
@export var spine_blend_time: float = 0.15

## The attack clip playing now (null when none).
var current: AttackAnimation
## The next heavy plays WeaponData.heavy_attack_alt (they take turns).
var _heavy_flip: bool = true
## Index of the next light attack.
var light_index: int = 0

var _kind: WeaponComponent.AttackKind = WeaponComponent.AttackKind.LIGHT
var _serial: int = 0
var _idle_time: float = INF
## The attack's phase_time when the clip reached its contact frame in the
## recovery (-1 = not yet).
var _contact_phase_time: float = -1.0
## Playback speed of the strike into contact after the attack has struck
## (-1 = not set yet).
var _strike_speed: float = -1.0
## Clip time when the player let go of this heavy attack.
var _release_clip_time: float = -1.0
## The swing ending now is cut short by the next one (a buffered press).
var _chaining: bool = false
## Length of the last frame (seconds of the body's own time).
var _frame_delta: float = 1.0 / 60.0
## The hands were closed for a punch and must open when it ends.
var _bare_fists: bool = false
## The free hands are clenched by _update_fists.
var _fists_clenched: bool = false
## The model's own action_spine_weight while an attack overrides it (NAN = none).
var _model_spine_weight: float = NAN
## Seconds into the playing parry clip where its guard is up (see _on_parry_started).
var _guard_time: float = 0.15
## The parry guard clip's play id (0 = none); whether it holds the guard.
var _parry_serial: int = 0
var _parry_holding: bool = false
## The attack clip is in its active frames (see _update_active_frames).
var _active: bool = false
## The stun clip's play id (0 = none), and whether it is the guard-break
## flinch that leads into the stagger.
var _stun_serial: int = 0
var _stun_flinch: bool = false
## The guard just broke: the stun that follows starts with a heavy flinch.
var _guard_broke: bool = false


static func get_hold_time(anim: AttackAnimation) -> float:
	return anim.hold_time if anim.hold_time > 0.0 else anim.contact_time


func _ready() -> void:
	# The playback speed is calculated for this frame's delta, so the model
	# must advance after the animator sets it.
	if model != null:
		process_priority = model.process_priority - 1
	if attack != null:
		attack.attack_started.connect(_on_attack_started)
		attack.struck.connect(_on_struck)
		attack.attack_finished.connect(_on_attack_finished)
		attack.chained.connect(func() -> void: _chaining = true)
	if weapon != null:
		weapon.attack_performed.connect(_on_attack_performed)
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
	# The body's own clock (a hit-stop slows it).
	if model != null:
		delta *= model.local_time_scale
	if delta > 0.0:
		_frame_delta = delta
	if attack == null or not attack.is_busy():
		_idle_time += delta
	_update_spine_weight(delta)
	_update_fists()
	_update_parry_guard()
	_update_stagger()
	if not is_playing():
		_set_active(false)
		return
	var speed := get_clip_speed()
	model.set_action_speed(speed)
	_update_active_frames()
	if model.get_action_time() >= current.end_time:
		_stop()


## Whether the playing attack is in its active frames (the weapon is live).
func is_in_active_frames() -> bool:
	return _active


## Opens the weapon's active frames when the clip reaches the attack's
## active start and closes them at its active end (AttackAnimation): the
## clip, not a timer, decides when the blade hurts.
func _update_active_frames() -> void:
	if attack == null or current == null:
		return
	var time := model.get_action_time()
	var live := (
		attack.is_attacking()
		and not attack.is_charging_heavy()
		and time >= current.get_active_start() - 0.0001
		and time < current.get_active_end()
	)
	_set_active(live)


func _set_active(live: bool) -> void:
	if live == _active:
		return
	_active = live
	if attack == null:
		return
	if live:
		attack.begin_active()
	else:
		attack.end_active()


func is_playing() -> bool:
	return current != null and model != null and model.get_action_serial() == _serial


## Playback speed the current attack clip should run at now: the speed
## that takes it to where AttackTimingWarper puts the swing.
func get_clip_speed() -> float:
	if current == null or attack == null:
		return 1.0
	var data := weapon.get_active_weapon()
	var time := model.get_action_time()
	var pace := attack.stamina.get_attack_speed_multiplier() if attack.stamina != null else 1.0
	var heavy := _kind == WeaponComponent.AttackKind.HEAVY
	match attack.phase:
		MeleeAttackComponent.Phase.WINDUP:
			if heavy and attack.releasing:
				if _release_clip_time < 0.0:
					_release_clip_time = time
				# Advance the pose through the frame that the model is about to draw.
				var elapsed := attack.phase_time + _frame_delta * pace
				var p := clampf(elapsed / maxf(attack.phase_length, 0.001), 0.0, 1.0)
				var target := lerpf(_release_clip_time, current.contact_time, p)
				return AttackTimingWarper.speed_to(time, target, _frame_delta)
			if heavy:
				var hold := get_hold_time(current)
				if time >= hold:
					return 0.0
				return pace * (hold - current.start_time) / maxf(data.heavy_charge_time, 0.001)
			var target := AttackTimingWarper.windup_time(
				current, attack.phase_time, attack.phase_length
			)
			return AttackTimingWarper.speed_to(time, target, _frame_delta)
		MeleeAttackComponent.Phase.RECOVERY:
			if time < current.contact_time - 0.001 and _contact_phase_time < 0.0:
				# Still short of contact (a released heavy): there in the strike
				# frames, at one pace set when the strike began.
				if _strike_speed < 0.0:
					_strike_speed = (
						(current.contact_time - time) / AttackTimingWarper.strike_seconds(current)
					)
					if heavy:
						_strike_speed = maxf(current.release_speed, _strike_speed)
				# Land on contact, not past it.
				return minf(_strike_speed, (current.contact_time - time) / _frame_delta)
			if _contact_phase_time < 0.0:
				_contact_phase_time = attack.phase_time
			var left := attack.phase_length - _contact_phase_time
			var target := AttackTimingWarper.recovery_time(
				current, attack.phase_time - _contact_phase_time, left
			)
			var speed := AttackTimingWarper.speed_to(time, target, _frame_delta)
			# The action layer fades itself out once the clip's end is less
			# than its fade-out away at this speed: never let the quick
			# follow-through run that close, the swing ends at end_time.
			var to_end := model.get_action_length(current.clip) - time
			return minf(speed, to_end / (ACTION_FADE_OUT * 1.1))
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
	_set_active(false)
	_kind = kind
	_set_bare_fists(true)
	_contact_phase_time = -1.0
	_strike_speed = -1.0
	_release_clip_time = -1.0
	current = null
	var data := weapon.get_active_weapon() if weapon != null else null
	# Dual wielding: a weapon in the off hand brings its two-handed set.
	var off_weapon := off_hand.weapon if off_hand != null and off_hand.is_available() else null
	var lights: Array[AttackAnimation] = []
	var heavy_attack: AttackAnimation = null
	if data != null:
		lights = data.light_attacks
		heavy_attack = data.heavy_attack
	if (
		data != null
		and data.use_off_hand_attacks
		and off_weapon != null
		and not off_weapon.dual_wield_light_attacks.is_empty()
	):
		lights = off_weapon.dual_wield_light_attacks
		if off_weapon.dual_wield_heavy_attack != null:
			heavy_attack = off_weapon.dual_wield_heavy_attack
	if data != null:
		if kind == WeaponComponent.AttackKind.HEAVY:
			current = heavy_attack
			if data.heavy_attack_alt != null:
				_heavy_flip = not _heavy_flip
				if _heavy_flip:
					current = data.heavy_attack_alt
			# A shield on the arm can bring its own heavy (one that keeps the
			# shield tucked in).
			var shield := off_hand.shield if off_hand != null and off_hand.has_usable_shield() else null
			if (
				data.use_off_hand_attacks
				and shield != null
				and shield.heavy_attack != null
				and data.model_scene != null
			):
				current = shield.heavy_attack
		elif not lights.is_empty():
			if _idle_time > combo_reset_time:
				light_index = 0
			current = lights[light_index % lights.size()]
			light_index += 1
	_idle_time = 0.0
	if current == null or model == null or not model.has_action(current.clip):
		current = null
		animation_changed.emit(null)
		return
	if current.spine_weight >= 0.0 and is_nan(_model_spine_weight):
		_model_spine_weight = model.action_spine_weight
	var fade_in := current.fade_in if current.fade_in >= 0.0 else ACTION_FADE_IN
	_serial = model.play_action(
		current.clip, current.start_time, 0.0, false, fade_in, ACTION_FADE_OUT
	)
	if current.body_weight >= 0.0:
		model.set_action_body_weight(current.body_weight)
	model.set_action_speed(get_clip_speed())
	animation_changed.emit(current)


## The blow lands where the playing attack aims it (high, mid or low).
func _on_attack_performed(_kind: WeaponComponent.AttackKind, hit: HitData) -> void:
	if hit != null and current != null:
		hit.height = current.hit_height


func _on_struck(_kind: WeaponComponent.AttackKind, _targets: Array[HurtboxComponent]) -> void:
	_contact_phase_time = -1.0
	_strike_speed = -1.0


func _on_attack_finished() -> void:
	if _chaining:
		# The next swing is on its way: leave this clip playing for it to
		# cover (a crossfade from blow to blow, never back through idle).
		_chaining = false
		current = null
		animation_changed.emit(null)
		return
	_set_bare_fists(false)
	_stop()


func _stop() -> void:
	_set_active(false)
	if is_playing():
		model.stop_action()
	current = null
	animation_changed.emit(null)


## Clench bare hands during melee actions. With a weapon, the free hand also
## stays closed during the combat stance. WeaponVisualComponent handles the
## weapon grip.
func _update_fists() -> void:
	if model == null or weapon == null:
		return
	var data := weapon.get_active_weapon()
	var armed := data != null and data.model_scene != null
	var fighting := (
		(attack != null and attack.is_busy())
		or (parry != null and parry.is_busy())
		or (off_hand != null and off_hand.blocking)
		or (armed and model.combat_stance > 0.05)
	)
	var free_hand := (
		not armed
		or not (
			data.two_handed
			or model.has_shield_in_hand
			or (off_hand != null and (off_hand.shield != null or off_hand.weapon != null))
		)
	)
	var clench := fighting and free_hand
	if clench == _fists_clenched:
		return
	_fists_clenched = clench
	model.set_fist(&"Left", clench)
	if not armed:
		model.set_fist(&"Right", clench)


## Punching with no weapon model: both hands close for the attack.
func _set_bare_fists(closed: bool) -> void:
	if model == null or weapon == null:
		return
	if not closed and not _bare_fists:
		return
	_bare_fists = false
	# The swing let go of the hands: _update_fists clenches them again if the
	# fight goes on.
	_fists_clenched = false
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
		or (off_hand != null and off_hand.has_usable_shield())
		or not model.has_action(parry_clip)
	):
		return
	var data := weapon.get_active_weapon() if weapon != null else null
	var rise := data.perfect_parry_window if data != null else 0.1
	var clip := parry_clip
	_guard_time = parry_guard_time
	if data != null and data.parry_clip != &"" and model.has_action(data.parry_clip):
		clip = data.parry_clip
		_guard_time = data.parry_guard_time
	_parry_serial = model.play_action(
		clip, 0.0, _guard_time / maxf(rise, 0.01), false, 0.05, 0.2
	)
	_parry_holding = true


## Holds the guard pose once it is up, while the window is open.
func _update_parry_guard() -> void:
	if not _parry_holding or not is_parry_guard_playing():
		return
	if model.get_action_time() >= _guard_time:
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
