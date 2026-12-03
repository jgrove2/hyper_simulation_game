class_name RestoreStaminaAbility
extends ItemAbility
## Consumable effect: gives stamina back at once (food, stamina draughts).

@export var amount: float = 30.0


func on_consumed(user: Node) -> void:
	var stamina := user.get_node_or_null(^"StaminaComponent") as StaminaComponent
	if stamina != null:
		stamina.restore(amount)
