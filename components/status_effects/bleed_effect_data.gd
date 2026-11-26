class_name BleedEffectData
extends StatusEffectData
## Bleed: drains health over time, then wears off.
##
## Total damage and damage per second come from the weapon's bleed Resource,
## so duration = total_damage / damage_per_second. Potions don't stop it.

@export var damage_per_second: float = 2.0
@export var total_damage: float = 10.0


func _init() -> void:
	id = &"bleed"
	display_name = "Bleed"


func get_duration() -> float:
	return total_damage / damage_per_second if damage_per_second > 0.0 else 0.0


func create_instance(potency: float) -> StatusEffect:
	return BleedEffect.new(self, potency)
