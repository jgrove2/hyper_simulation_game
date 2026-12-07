class_name HitData
extends RefCounted
## One hit, fully described, travelling from an attacker to a target.
##
## Built by WeaponComponent (or an enemy's natural attack such as a bite),
## possibly modified by item abilities, then handed to the target's
## HurtboxComponent, which resolves armor and applies it.

## Where on the body the blow lands: the victim's flinch and recoil follow
## it (a high blow snaps the head, a low one folds the gut).
enum Height { MID, HIGH, LOW }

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
## Where on the body it lands (the attack's AttackAnimation.hit_height).
var height: Height = Height.MID
## The node that caused the hit (attacker entity), may be null.
var source: Node = null
## Impact micro-freeze both bodies take when it connects (CombatHitStop):
## seconds and clock scale. 0 seconds = none.
var hit_stop_duration: float = 0.0
var hit_stop_scale: float = CombatHitStop.DEFAULT_SCALE

## Where the weapon touched this target (set per target by HitboxComponent
## when the swing is tracked; [member has_contact] false for an area strike).
## World space.
var has_contact: bool = false
var contact_point: Vector3 = Vector3.ZERO
## Unit direction the weapon was moving at the contact (zero when unknown).
var contact_motion: Vector3 = Vector3.ZERO
## The weapon met this target's raised shield, not its body.
var struck_shield: bool = false

## Set by the target's HurtboxComponent while the hit is received:
## Turned aside by a parry (no damage, stun or knockback).
var parried: bool = false
## The parry came inside the perfect window: the attacker is stunned.
var perfect_parry: bool = false
## Taken on a raised shield (less damage, no stun, less push).
var blocked: bool = false
## Seconds the attacker is stunned for (the defender's weapon's
## perfect_parry_stun_duration). 0 unless perfect_parry.
var parry_stun_duration: float = 0.0


func causes_stun() -> bool:
	return stun_duration > 0.0
