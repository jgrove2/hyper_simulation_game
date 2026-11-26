class_name DamageCalculator
extends RefCounted
## Pure functions that turn a HitData into final health damage.
##
## Armor is a flat reduction for now: effective armor = armor minus the hit's
## armor penetration (never below 0), and damage = amount minus effective
## armor (never below 0). Tweak the formula here only; every entity uses it.


static func get_effective_armor(armor: float, armor_penetration: float) -> float:
	return maxf(armor - armor_penetration, 0.0)


static func resolve(hit: HitData, armor: float) -> float:
	return maxf(hit.amount - get_effective_armor(armor, hit.armor_penetration), 0.0)
