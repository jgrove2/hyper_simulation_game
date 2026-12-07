class_name VoidCreature
extends Creature
## A void creature: the body of the player and of every humanoid NPC.
##
## Everything a Creature has, plus a hitbox, weapon (fists when nothing is
## equipped), melee attack, parry, off hand (shield) and a facing ring. It is
## drawn by a PixelModel: a rigged 3D model (Mixamo-compatible skeleton) rendered as live pixel art
## that turns freely to face the aim. Each step it feeds the controller's
## attack button to the MeleeAttackComponent and the block button to the
## ParryComponent (a press opens a parry window) and, with a shield, to the
## OffHandComponent (holding blocks). While stunned it drops all of that.
## Who is in control is the only difference between the player
## (PlayerController) and an NPC.
##
## Idle and jog clips play as a blend steered by velocity relative to the
## facing. WeaponVisualComponent shows the equipped weapon on the body or in
## the hand; CombatAnimator plays attack and hit clips over the locomotion.
## VoidAppearanceComponent shows the void's own skin shade, eye colour and
## body shapes ([member appearance], else the data's).
## Feel: a blow that connects freezes attacker and victim alone for a moment
## (CombatHitStop; CombatReceiver on the victim's side, plus its directional
## flinch), and so does a parry. Clips with root motion move the body
## (RootMotionComponent), and a committed blow holds it still meanwhile.

## This void's own look. Wins over VoidData.appearance, so one NPC can look
## different from the rest of its kind (a spawner sets this). Null = use
## the data's.
@export var appearance: VoidAppearance:
	set(value):
		appearance = value
		if is_node_ready():
			_apply_appearance()

## Bare hands raised: with nothing wielded the weapon key holsters or raises
## the fists, the guard and clenched hands staying up until it is pressed again.
var fists_up: bool = false
var _attack_was_held: bool = false
## Attack input is ignored until the button is let go (it drew the weapon).
var _attack_blocked: bool = false

@onready var weapon: WeaponComponent = $WeaponComponent
@onready var facing_indicator: FacingIndicator = $FacingIndicator
@onready var hitbox: HitboxComponent = $HitboxComponent
@onready var attack: MeleeAttackComponent = $MeleeAttackComponent
@onready var off_hand: OffHandComponent = $OffHandComponent
@onready var parry: ParryComponent = $ParryComponent
@onready var weapon_visual: WeaponVisualComponent = $WeaponVisualComponent
@onready var appearance_component: VoidAppearanceComponent = $VoidAppearanceComponent
@onready var receiver: CombatReceiver = $CombatReceiver
@onready var clothing: ClothingVisualComponent = $ClothingVisualComponent


func _ready() -> void:
	super()
	weapon.weapon_changed.connect(_on_weapon_changed)
	attack.struck.connect(_on_struck)
	attack.impact.connect(_on_impact)
	attack.parried.connect(_on_swing_parried)
	parry.parried.connect(_on_parried)
	if stun != null:
		attack.stunned.connect(stun.stun)
		off_hand.stunned.connect(stun.stun)


func apply_data() -> void:
	if data is VoidData:
		var void_data := data as VoidData
		facing_indicator.visible = void_data.show_facing_indicator
		if visual.locomotion != void_data.locomotion:
			visual.locomotion = void_data.locomotion
		if visual.actions != void_data.combat_animations:
			visual.actions = void_data.combat_animations
		# Before the model: a mode change rebuilds the copies too.
		visual.pixel_mode = void_data.pixel_mode
		if void_data.model_scene != null and visual.model_scene != void_data.model_scene:
			visual.model_scene = void_data.model_scene
		visual.locomotion_speed = void_data.jog_animation_speed
	super()
	if data is VoidData:
		var void_data := data as VoidData
		visual.pixel_size = visual.capture_size.y / float(void_data.capture_pixels)
		visual.emission_strength = void_data.eye_glow
		visual.glow_halo = void_data.eye_halo
		visual.soft_glow_radius = void_data.eye_soft_glow_radius
		visual.soft_glow = void_data.eye_soft_glow
		visual.bloom_boost = void_data.eye_bloom
		visual.void_rim_color = void_data.void_rim_color
		visual.void_rim_strength = void_data.void_rim_strength
		visual.void_rim_width = void_data.void_rim_width
	_apply_appearance()


## The look shown now: [member appearance], else the data's, else null.
func get_appearance() -> VoidAppearance:
	if appearance != null:
		return appearance
	return (data as VoidData).appearance if data is VoidData else null


func _apply_appearance() -> void:
	if appearance_component != null:
		appearance_component.appearance = get_appearance()


func _update_actions(delta: float) -> void:
	var has_brain := controller != null
	var held := has_brain and controller.is_attack_held()
	var block_held := has_brain and controller.is_block_held()
	if is_stunned():
		_update_stunned(held, block_held, delta)
		return
	attack.update(_filter_attack(held), delta)
	if has_brain and controller.is_toggle_weapon_pressed() and not attack.is_busy():
		if _is_unarmed():
			fists_up = not fists_up
			if not fists_up:
				visual.end_combat()
		else:
			weapon_visual.toggle()
	if fists_up and not _is_unarmed():
		fists_up = false
	# Guarding needs the weapon ready and no swing under way; a shield also
	# needs the weapon drawn (on the back it can't be raised).
	var can_guard := weapon_visual.is_ready_to_attack() and not attack.is_busy()
	if off_hand.shield != null:
		can_guard = can_guard and weapon_visual.drawn
	parry.update(block_held, delta, can_guard)
	off_hand.set_blocking(block_held and can_guard)
	movement.speed_multiplier = off_hand.get_move_multiplier()
	# Swinging, guarding or reeling keeps the combat stance up.
	if attack.is_busy() or off_hand.blocking or parry.is_busy() or fists_up:
		visual.notify_combat()


## Nothing in the hands: no weapon equipped (or none with a model).
func _is_unarmed() -> bool:
	var data := weapon.get_active_weapon()
	return data == null or data.model_scene == null


## Stunned: no attack, block or parry; buttons held now count again only
## once they are let go.
func _update_stunned(held: bool, block_held: bool, delta: float) -> void:
	visual.notify_combat()
	attack.cancel()
	attack.update(false, delta)
	_attack_was_held = held
	_attack_blocked = true
	parry.cancel()
	parry.update(block_held, delta, false)
	off_hand.set_blocking(false)
	movement.speed_multiplier = 1.0


## A holstered weapon can't attack: the press draws it instead, and the
## button counts again once the weapon is fully drawn and it has been let go.
## Presses while drawing or sheathing do nothing. Fists always attack.
## No attack during a parry window or its recovery either (the button
## counts again once let go).
func _filter_attack(held: bool) -> bool:
	var pressed := held and not _attack_was_held
	_attack_was_held = held
	if not held:
		_attack_blocked = false
	elif not attack.is_busy() and parry.is_busy():
		_attack_blocked = true
	elif not attack.is_busy() and not weapon_visual.is_ready_to_attack():
		_attack_blocked = true
		if pressed and not weapon_visual.is_drawing() and not weapon_visual.drawn:
			weapon_visual.draw()
	return held and not _attack_blocked


func _cancel_actions() -> void:
	attack.cancel()
	parry.cancel()
	off_hand.set_blocking(false)
	movement.speed_multiplier = 1.0


## stun > attack > hurt > walk > idle. Without an attack clip the model keeps
## its walk or idle pose while it swings. The velocity steers the jog blend
## (forward, backward or strafing, relative to where the creature faces).
func _update_sprite_state() -> void:
	visual.move_velocity = velocity
	if not is_stunned() and attack.is_attacking() and visual.has_state(&"attack"):
		visual.set_state(&"attack", attack.get_animation_speed())
	else:
		super()


## Swings flatten the grass in the hit area (weapons whose slash data says so).
func _on_struck(_kind: WeaponComponent.AttackKind, _targets: Array[HurtboxComponent]) -> void:
	var active := weapon.get_active_weapon()
	if active == null or active.slash_effect == null or not active.slash_effect.flatten_grass:
		return
	for grass in get_tree().get_nodes_in_group(&"grass_field"):
		if grass.has_method(&"stamp_trample_sector"):
			grass.stamp_trample_sector(
				global_position, facing.aim_vector, active.hit_radius, active.hit_arc_degrees
			)


func _on_weapon_changed(_new_weapon: WeaponData) -> void:
	attack.cancel()
	parry.cancel()


## A committed blow holds the body still: no walking out of a strike.
func _filter_move_input(input: Vector2) -> Vector2:
	return Vector2.ZERO if attack.holds_movement() else input


## Our blow connected: freeze with the victim (it freezes itself through its
## CombatReceiver, for the same length).
func _on_impact(hit: HitData, _targets: Array[HurtboxComponent]) -> void:
	if hit_stop != null:
		hit_stop.freeze(hit.hit_stop_duration, hit.hit_stop_scale)


## Parries freeze both sides: the defender here...
func _on_parried(_hit: HitData, perfect: bool) -> void:
	if hit_stop != null:
		hit_stop.freeze(CombatHitStop.PERFECT_PARRY if perfect else CombatHitStop.PARRY)


## ...and the attacker whose swing was turned aside here.
func _on_swing_parried(hit: HitData) -> void:
	if hit_stop != null:
		hit_stop.freeze(CombatHitStop.PERFECT_PARRY if hit.perfect_parry else CombatHitStop.PARRY)
