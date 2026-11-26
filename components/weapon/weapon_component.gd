class_name WeaponComponent
extends Node
## Turns the equipped WeaponData into hits. Shared by player and humans.
##
## It does not detect targets (a hitbox will) or animate. It answers: what
## does this attack cost, and what HitData does it produce? Without a weapon
## equipped it falls back to [member unarmed] (fists).
## When the wielder can't afford the attack, it still happens but drains the
## remaining stamina and deals the stamina component's exhausted damage.

signal weapon_changed(weapon: WeaponData)
signal attack_performed(kind: AttackKind, hit: HitData)

enum AttackKind { LIGHT, HEAVY }

## Equipped weapon. Null means unarmed.
@export var weapon: WeaponData:
	set(value):
		weapon = value
		weapon_changed.emit(get_active_weapon())
## Used when nothing is equipped.
@export var unarmed: WeaponData
@export var stamina: StaminaComponent
## The entity making the hits, stored on each HitData as its source.
@export var wielder: Node
## Skills the wielder has. Placeholder until the skill system exists.
@export var known_skills: Array[StringName] = []


func get_active_weapon() -> WeaponData:
	return weapon if weapon != null else unarmed


func equip(new_weapon: WeaponData) -> void:
	weapon = new_weapon


func unequip() -> void:
	weapon = null


func is_skilled_with(data: WeaponData) -> bool:
	return data.required_skill == &"" or known_skills.has(data.required_skill)


func get_stamina_cost(kind: AttackKind) -> float:
	var data := get_active_weapon()
	if data == null:
		return 0.0
	var cost := data.heavy_stamina_cost if kind == AttackKind.HEAVY else data.light_stamina_cost
	if not is_skilled_with(data):
		cost *= data.unskilled_stamina_multiplier
	return cost


## Builds the hit for an attack without spending stamina. Abilities on the
## weapon get to modify it. Returns null if no weapon or unarmed is set.
func build_hit(kind: AttackKind) -> HitData:
	var data := get_active_weapon()
	if data == null:
		return null
	var heavy := kind == AttackKind.HEAVY
	var hit := HitData.new()
	hit.is_heavy = heavy
	hit.amount = data.base_damage * (data.heavy_damage_multiplier if heavy else 1.0)
	hit.damage_type = data.damage_type
	hit.armor_penetration = data.armor_penetration
	hit.stun_duration = data.heavy_stun_duration if heavy else data.stun_duration
	hit.knockback = data.heavy_knockback if heavy else data.knockback
	hit.source = wielder
	for ability in data.abilities:
		if ability != null:
			ability.modify_hit(hit)
	return hit


## Spends stamina and returns the resulting hit. Exhausted attacks drain the
## rest of the stamina and hit for less.
func perform_attack(kind: AttackKind) -> HitData:
	var hit := build_hit(kind)
	if hit == null:
		return null
	if stamina != null:
		var cost := get_stamina_cost(kind)
		if not stamina.try_spend(cost):
			stamina.drain(cost)
			hit.amount *= stamina.get_damage_multiplier()
	attack_performed.emit(kind, hit)
	return hit
