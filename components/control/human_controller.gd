class_name HumanController
extends Node
## Decides where a Human wants to go. The Human asks its controller every
## physics step; it never reads devices or AI itself.
##
## This base class is a controller that stands still, which is what an idle
## NPC does today. PlayerController reads the player's input; an AI
## controller for enemies and NPCs will come with the generic human enemy.

## When not null, returned instead of the real move input (tests, cutscenes).
var move_override: Variant = null


## Desired movement: x = right, y = down the screen, length 0..1.
func get_move_input() -> Vector2:
	if move_override != null:
		return move_override
	return _read_move_input()


## Camera yaw the input is relative to. Defaults to the active camera.
func get_view_yaw() -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera.global_rotation.y if camera != null else 0.0


## Override in subclasses.
func _read_move_input() -> Vector2:
	return Vector2.ZERO
