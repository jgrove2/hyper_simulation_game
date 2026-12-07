extends Creature

@onready var wildlife := controller as SkittishAnimalController


func _update_sprite_state() -> void:
	if is_stunned() or is_hurt() or wildlife == null:
		super._update_sprite_state()
	elif movement.is_moving:
		visual.set_state(&"gallop" if wildlife.state == SkittishAnimalController.State.FLEEING else &"walk")
	elif wildlife.state == SkittishAnimalController.State.GRAZING:
		visual.set_state(&"graze")
	else:
		visual.set_state(&"idle", get_idle_speed())
