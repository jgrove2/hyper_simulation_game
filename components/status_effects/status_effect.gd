@abstract
class_name StatusEffect
extends RefCounted
## Runtime instance of a status effect on one target.
##
## Owned and ticked by a StatusEffectComponent. Subclasses implement
## [method tick] and [method is_finished].

var data: StatusEffectData
## 1.0 is full strength; resistance lowers it.
var potency: float = 1.0


func _init(effect_data: StatusEffectData, effect_potency: float = 1.0) -> void:
	data = effect_data
	potency = effect_potency


## Advances the effect by [param delta] seconds against [param target].
@abstract func tick(delta: float, target: StatusEffectComponent) -> void


@abstract func is_finished() -> bool
