class_name CureInjuryAbility
extends ItemAbility
## Consumable effect: removes all lasting injury (does not heal).


func on_consumed(user: Node) -> void:
	var health := user.get_node_or_null(^"HealthComponent") as HealthComponent
	if health != null:
		health.cure_injury()
