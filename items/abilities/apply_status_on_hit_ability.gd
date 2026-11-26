class_name ApplyStatusOnHitAbility
extends ItemAbility
## Adds a status effect (e.g. bleed) to every hit made with this item.

@export var effect: StatusEffectData


func modify_hit(hit: HitData) -> void:
	if effect != null:
		hit.status_effects.append(effect)
