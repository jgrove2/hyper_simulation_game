class_name ReachScore
extends RefCounted
## How the player chooses what interact acts on, shared by PickupComponent
## (items on the ground) and LootComponent (corpses, chests): ground distance
## plus a penalty for facing away. Lower is better.


## Distance from [param from] to [param to] on the ground plane, metres.
static func ground_distance(from: Vector3, to: Vector3) -> float:
	return Vector2(to.x - from.x, to.z - from.z).length()


## Ground distance plus [param facing_weight] metres per radian between
## [param look] and the direction to [param to]. A zero [param look] (no
## facing) scores distance alone.
static func score(from: Vector3, to: Vector3, look: Vector3, facing_weight: float) -> float:
	var offset := to - from
	offset.y = 0.0
	var dist := offset.length()
	if look == Vector3.ZERO or dist < 0.05:
		return dist
	return dist + facing_weight * look.angle_to(offset)
