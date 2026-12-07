class_name ShieldGuard
extends Area3D
## The face of a raised shield, as something a blade can strike. Built by
## ShieldVisualComponent on the shield in the game-world copy of the model
## and following it as the arm moves.
##
## It sits on the "shields" physics layer only while the shield is raised
## (OffHandComponent.blocking): a blade that touches it is blocked. A
## lowered shield (on the back, or the arm down) catches nothing.
## HitboxComponent finds it in its sweeps and hands the hit to [member hurtbox]
## with HitData.struck_shield set.

const LAYER := 1 << 3

## The body the shield protects.
var hurtbox: HurtboxComponent
var off_hand: OffHandComponent


## A guard of [param size] centred on [param center] (shield space).
static func create(
	size: Vector3, center: Vector3, guarded: HurtboxComponent, hand: OffHandComponent
) -> ShieldGuard:
	var guard := ShieldGuard.new()
	guard.name = "ShieldGuard"
	guard.hurtbox = guarded
	guard.off_hand = hand
	guard.monitoring = false
	guard.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	guard.add_child(shape)
	return guard


func _ready() -> void:
	if off_hand != null:
		off_hand.blocking_changed.connect(_set_raised)
	_set_raised(off_hand != null and off_hand.blocking)


## Whether a blade can strike it now.
func is_raised() -> bool:
	return collision_layer != 0


func _set_raised(raised: bool) -> void:
	collision_layer = LAYER if raised else 0
