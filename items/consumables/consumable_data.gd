class_name ConsumableData
extends ItemData
## Something used up: potions and food. Its effects are ItemAbilities with
## [method ItemAbility.on_consumed] (HealAbility, RestoreStaminaAbility,
## CureInjuryAbility, ...). Use one through InventoryComponent.use_item.

## Verb shown on the inventory's use button.
@export var use_verb: String = "Use"


## Runs every ability's on_consumed on [param user]. Dead users can't.
## Returns whether the item was consumed.
func consume(user: Node) -> bool:
	if user == null:
		return false
	var health := user.get_node_or_null(^"HealthComponent") as HealthComponent
	if health != null and health.is_dead():
		return false
	for ability in abilities:
		if ability != null:
			ability.on_consumed(user)
	return true
