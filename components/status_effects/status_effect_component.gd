class_name StatusEffectComponent
extends Node
## Holds and ticks every active status effect on its owner.
##
## Shared by player and enemies. Each [method apply] adds a new stacked
## instance. Resistances (from armor later) scale potency per effect id:
## 0.0 = no resistance, 1.0 = immune.

signal effect_applied(effect: StatusEffect)
signal effect_expired(effect: StatusEffect)

## Health the effects damage. Wire it in the entity scene.
@export var health: HealthComponent
## Effect id -> resistance (0..1). Example: {&"bleed": 0.5}.
@export var resistances: Dictionary[StringName, float] = {}

var _active: Array[StatusEffect] = []


func _ready() -> void:
	if health != null:
		health.died.connect(clear_all)


func _physics_process(delta: float) -> void:
	tick(delta)


## Applies a new stack of [param effect_data]. Returns the instance, or null
## if fully resisted or the owner is dead.
func apply(effect_data: StatusEffectData) -> StatusEffect:
	if effect_data == null or (health != null and health.is_dead()):
		return null
	var potency := 1.0 - clampf(resistances.get(effect_data.id, 0.0), 0.0, 1.0)
	if potency <= 0.0:
		return null
	var effect := effect_data.create_instance(potency)
	_active.append(effect)
	effect_applied.emit(effect)
	return effect


func tick(delta: float) -> void:
	for effect in _active.duplicate():
		effect.tick(delta, self)
		if effect.is_finished():
			_active.erase(effect)
			effect_expired.emit(effect)


func get_active_effects() -> Array[StatusEffect]:
	return _active.duplicate()


func get_stack_count(effect_id: StringName) -> int:
	return _active.filter(func(e: StatusEffect) -> bool: return e.data.id == effect_id).size()


func has_effect(effect_id: StringName) -> bool:
	return get_stack_count(effect_id) > 0


func clear_all() -> void:
	_active.clear()
