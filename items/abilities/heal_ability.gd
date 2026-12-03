class_name HealAbility
extends ItemAbility
## Consumable effect: heals the user (potions, food). Lasting injury still
## caps it; see HealthComponent.

@export var amount: float = 25.0


func on_consumed(user: Node) -> void:
	var health := user.get_node_or_null(^"HealthComponent") as HealthComponent
	if health != null:
		health.heal(amount)
