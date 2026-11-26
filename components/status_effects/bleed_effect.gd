class_name BleedEffect
extends StatusEffect
## Runtime bleed: deals damage_per_second until total_damage is dealt.
## Potency scales both, so resisted bleeds last the same time but hurt less.

var remaining_damage: float = 0.0


func _init(effect_data: BleedEffectData, effect_potency: float = 1.0) -> void:
	super(effect_data, effect_potency)
	remaining_damage = effect_data.total_damage * effect_potency


func tick(delta: float, target: StatusEffectComponent) -> void:
	var bleed := data as BleedEffectData
	var damage := minf(bleed.damage_per_second * potency * delta, remaining_damage)
	remaining_damage -= damage
	if target.health != null:
		target.health.take_damage(damage)


func is_finished() -> bool:
	return remaining_damage <= 0.0
