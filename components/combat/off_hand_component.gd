class_name OffHandComponent
extends Node
## What the off hand carries (a shield, or a weapon for dual wielding) and
## whether a shield is held up.
##
## The body decides when blocking is allowed (set_blocking). HurtboxComponent
## passes every hit's damage through [method absorb], which marks blocked
## hits (HitData.blocked). A block that empties the stamina breaks the guard:
## the block drops and [signal stunned] asks for the shield's guard_break_stun.

signal shield_changed(shield: ShieldData)
signal availability_changed(available: bool)
## A weapon went into (or out of) the off hand: dual wielding.
signal weapon_changed(weapon: WeaponData)
signal blocking_changed(blocking: bool)
signal hit_blocked(hit: HitData)
## A blocked hit emptied the stamina (comes after hit_blocked).
signal guard_broken(hit: HitData)
## The broken guard knocks the wielder off balance (comes after guard_broken).
signal stunned(duration: float)

@export var facing: FacingComponent
@export var stamina: StaminaComponent
@export var main_hand: WeaponComponent
## Where the protected arc is measured from.
@export var wielder: Node3D

var shield: ShieldData
## A one-handed weapon held in the off hand (a dagger beside the main weapon).
## It and the shield take turns: equipping one takes off the other.
var weapon: WeaponData
var blocking: bool = false
var _available := true


func _ready() -> void:
	if main_hand != null:
		_main_hand_changed(main_hand.get_active_weapon())
		main_hand.weapon_changed.connect(_main_hand_changed)


func is_available() -> bool:
	return _available


func has_usable_shield() -> bool:
	return is_available() and shield != null


func _main_hand_changed(data: WeaponData) -> void:
	var available := data == null or not data.two_handed
	if available == _available:
		return
	_available = available
	if not available:
		set_blocking(false)
	availability_changed.emit(available)


func equip(new_shield: ShieldData) -> void:
	if new_shield == shield or (new_shield != null and not is_available()):
		return
	set_blocking(false)
	var clears_weapon := new_shield != null and weapon != null
	if clears_weapon:
		weapon = null
	shield = new_shield
	if clears_weapon:
		weapon_changed.emit(null)
	shield_changed.emit(shield)


## Puts [param new_weapon] in the off hand (null empties it).
func equip_weapon(new_weapon: WeaponData) -> void:
	if new_weapon == weapon:
		return
	if new_weapon != null and (new_weapon.two_handed or not is_available()):
		return
	var clears_shield := new_weapon != null and shield != null
	if clears_shield:
		set_blocking(false)
		shield = null
	weapon = new_weapon
	if clears_shield:
		shield_changed.emit(null)
	weapon_changed.emit(weapon)


func unequip() -> void:
	equip(null)


func can_block() -> bool:
	return has_usable_shield() and (stamina == null or not stamina.is_exhausted())


func set_blocking(value: bool) -> void:
	value = value and can_block()
	if value == blocking:
		return
	blocking = value
	blocking_changed.emit(blocking)


## Movement speed multiplier right now.
func get_move_multiplier() -> float:
	return shield.move_multiplier if blocking else 1.0


## Share of a blocked hit's damage (and push) the shield takes out.
func get_damage_reduction() -> float:
	return shield.damage_reduction if shield != null else 0.0


## Whether the raised shield stops [param hit]. A tracked blow is blocked
## when the blade met the shield itself (HitData.struck_shield, from a
## ShieldGuard): one that came round it is not. A blow without a contact
## point (an area strike) is blocked when it comes from inside the shield's
## arc. Hits without a source (poison, falls) can't be blocked.
func is_blocked(hit: HitData) -> bool:
	if not blocking or shield == null:
		return false
	if hit.has_contact:
		return hit.struck_shield
	if wielder == null or facing == null or not (hit.source is Node3D):
		return false
	return HitboxComponent.is_in_arc(
		wielder.global_position,
		facing.aim_vector,
		(hit.source as Node3D).global_position,
		shield.block_arc_degrees
	)


## The part of [param damage] that gets past the shield. Spends stamina and
## marks [param hit] blocked.
func absorb(hit: HitData, damage: float) -> float:
	if not is_blocked(hit):
		return damage
	hit.blocked = true
	var stopped := damage * shield.damage_reduction
	var cost := stopped * shield.stamina_per_blocked_damage
	if stamina != null and cost > 0.0:
		# drain() returns what stamina could not pay: that part gets through.
		stopped *= 1.0 - stamina.drain(cost) / cost
	hit_blocked.emit(hit)
	if stamina != null and cost > 0.0 and stamina.current_stamina <= 0.0:
		_break_guard(hit)
	return damage - stopped


func _break_guard(hit: HitData) -> void:
	var stun_time := shield.guard_break_stun
	set_blocking(false)
	guard_broken.emit(hit)
	stunned.emit(stun_time)
