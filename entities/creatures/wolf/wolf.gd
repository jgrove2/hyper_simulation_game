extends Creature

@onready var attack: MeleeAttackComponent = $MeleeAttackComponent


func _ready() -> void:
	super()
	attack.stunned.connect(stun.stun)


func _update_actions(delta: float) -> void:
	hurtbox_shape.rotation.y = FacingComponent.yaw_of(facing.aim_vector)
	if is_stunned():
		attack.cancel()
		attack.update(false, 0.0)
	else:
		attack.update(controller != null and controller.is_attack_held(), delta)


func _cancel_actions() -> void:
	attack.cancel()
	attack.update(false, 0.0)


func _filter_move_input(input: Vector2) -> Vector2:
	return Vector2.ZERO if attack.holds_movement() else input


func _update_sprite_state() -> void:
	if is_stunned():
		super._update_sprite_state()
		return
	if attack.is_attacking():
		visual.set_state(&"attack", attack.get_animation_speed())
		return
	var brain := controller as WolfController
	if brain != null and not is_hurt():
		if brain.state == WolfController.State.ALERT:
			visual.set_state(&"idle_2_headlow")
			return
		if brain.state == WolfController.State.CHASE and movement.is_moving:
			visual.set_state(&"gallop")
			return
	super._update_sprite_state()
