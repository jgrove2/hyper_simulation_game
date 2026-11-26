class_name PlayerInputComponent
extends Node
## Reads the player's controls into plain values other components use.
## Enemies get an AI component with the same outputs instead of this.
## Tests set [member move_override] to drive the player without devices.

## When not null, returned instead of the real move input.
var move_override: Variant = null


func get_move_input() -> Vector2:
	if move_override != null:
		return move_override
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
