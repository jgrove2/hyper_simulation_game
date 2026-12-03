class_name HitData
extends RefCounted
## One hit, fully described, travelling from an attacker to a target.
##
## Built by WeaponComponent (or an enemy's natural attack such as a bite),
## possibly modified by item abilities, then handed to the target's
## HurtboxComponent, which resolves armor and applies it.

## Raw damage before armor.
var amount: float = 0.0
var damage_type: DamageType.Kind = DamageType.Kind.NORMAL
## Armor ignored by this hit (pierce and blunt weapons).
var armor_penetration: float = 0.0
## Stun length in seconds. 0 means no stun.
var stun_duration: float = 0.0
## Push strength applied to the target.
var knockback: float = 0.0
var is_heavy: bool = false
## Status effects to apply to whoever this hit lands on.
var status_effects: Array[StatusEffectData] = []
## The node that caused the hit (attacker entity), may be null.
var source: Node = null

## Set by the target's HurtboxComponent while the hit is received:
## Turned aside by a parry (no damage, no effects).
var parried: bool = false
## The parry came inside the perfect window: the attacker is stunned.
var perfect_parry: bool = false
## Taken on a raised shield (less damage, no effects or stun, less push).
var blocked: bool = false
## Seconds the attacker is stunned for (the defender's weapon's
## perfect_parry_stun_duration). 0 unless perfect_parry.
var parry_stun_duration: float = 0.0


func causes_stun() -> bool:
	return stun_duration > 0.0
