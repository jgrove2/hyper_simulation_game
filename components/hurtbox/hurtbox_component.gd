class_name HurtboxComponent
extends Area3D
## The receiving end of every hit. Shared by player and enemies.
##
## Resolves armor, sends final damage to HealthComponent, applies the hit's
## status effects, and announces stuns and knockback for movement/animation
## to react to. Blocking and parrying will hook in here before damage.

## A hit is about to be applied (before damage, so before any death it causes).
signal hit_incoming(hit: HitData)
signal hit_received(hit: HitData, damage_dealt: float)
signal stunned(duration: float)
signal knocked_back(strength: float, source: Node)

@export var health: HealthComponent
@export var status_effects: StatusEffectComponent
## Flat armor. Placeholder until equipment provides it.
@export var armor: float = 0.0


## Applies [param hit] to the owner. Returns the health damage dealt.
func receive_hit(hit: HitData) -> float:
	if hit == null or (health != null and health.is_dead()):
		return 0.0
	hit_incoming.emit(hit)
	var damage := DamageCalculator.resolve(hit, armor)
	var dealt := health.take_damage(damage) if health != null else 0.0
	if status_effects != null:
		for effect in hit.status_effects:
			status_effects.apply(effect)
	if hit.knockback > 0.0:
		knocked_back.emit(hit.knockback, hit.source)
	if hit.causes_stun():
		stunned.emit(hit.stun_duration)
	hit_received.emit(hit, dealt)
	return dealt
