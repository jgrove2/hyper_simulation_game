class_name EntityController
extends Node
## The brain slot of every Creature (humans, warthogs, wolves). The body asks
## its controller every physics step where to go, where to aim and whether
## to attack; it never reads devices or AI itself.
##
## This base class stands still, which is what idle NPCs and animals do
## today. PlayerController reads the player's input; AI controllers for
## enemies and animals will plug into the same slot.

## When not null, returned instead of the real move input (tests, cutscenes).
var move_override: Variant = null
## Set to a Vector3 to force the aim (tests, cutscenes). Null = normal aim.
var aim_override: Variant = null
## Set to a bool to force the attack button (tests, scripts). Null = normal.
var attack_override: Variant = null


## Desired movement: x = right, y = down the screen, length 0..1.
func get_move_input() -> Vector2:
	if move_override != null:
		return move_override
	return _read_move_input()


## Camera yaw the input is relative to. Defaults to the active camera.
## Ground-plane direction the human should face, or null to face where it
## walks. The player aims with the mouse or right stick; an NPC will aim at
## its target.
func get_aim() -> Variant:
	if aim_override != null:
		return aim_override
	return _read_aim()


## Whether the attack button is down. Tap = light, hold = heavy; the
## MeleeAttackComponent works out which.
func is_attack_held() -> bool:
	if attack_override != null:
		return attack_override
	return _read_attack_held()


func get_view_yaw() -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera.global_rotation.y if camera != null else 0.0


## Override in subclasses.
func _read_move_input() -> Vector2:
	return Vector2.ZERO


func _read_aim() -> Variant:
	return null


func _read_attack_held() -> bool:
	return false
