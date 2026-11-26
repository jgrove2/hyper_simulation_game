class_name PlayerController
extends HumanController
## Human controller driven by the player's devices: WASD / left stick,
## relative to the camera rig's snapped yaw.

@export var camera_rig: CameraRig


func get_view_yaw() -> float:
	if camera_rig != null:
		return camera_rig.get_target_yaw()
	return super()


func _read_move_input() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
