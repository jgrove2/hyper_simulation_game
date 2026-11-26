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


func causes_stun() -> bool:
	return stun_duration > 0.0
