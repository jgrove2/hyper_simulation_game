class_name PlayerController
extends EntityController
## Controller driven by the player's devices: WASD / left stick to
## move, relative to the camera rig's snapped yaw; mouse or right stick to
## aim. Whichever aim device was used last wins. Before either is touched,
## the player faces where they walk.

enum AimDevice { NONE, MOUSE, STICK }

@export var camera_rig: CameraRig
## Where the aim is measured from. Defaults to the parent body.
@export var aim_origin: Node3D
## Right stick strength needed to aim with it.
@export_range(0.0, 1.0) var stick_deadzone: float = 0.3

var aim_device: AimDevice = AimDevice.NONE


## Ground direction from [param origin] to the point under [param screen_pos]
## on the horizontal plane at the origin's height. Zero when the ray misses.
static func aim_from_screen(camera: Camera3D, screen_pos: Vector2, origin: Vector3) -> Vector3:
	var ray_origin := camera.project_ray_origin(screen_pos)
	var ray_dir := camera.project_ray_normal(screen_pos)
	var hit: Variant = Plane(Vector3.UP, origin.y).intersects_ray(ray_origin, ray_dir)
	if hit == null:
		return Vector3.ZERO
	var flat := (hit as Vector3) - origin
	flat.y = 0.0
	return flat


func _ready() -> void:
	if aim_origin == null and get_parent() is Node3D:
		aim_origin = get_parent()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		aim_device = AimDevice.MOUSE


func get_view_yaw() -> float:
	if camera_rig != null:
		return camera_rig.get_target_yaw()
	return super()


func _read_move_input() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")


func _read_attack_held() -> bool:
	return Input.is_action_pressed(&"attack")


func _read_toggle_weapon_pressed() -> bool:
	return Input.is_action_just_pressed(&"toggle_weapon")


func _read_block_held() -> bool:
	return Input.is_action_pressed(&"block")


func _read_interact_pressed() -> bool:
	return Input.is_action_just_pressed(&"interact")


func _read_interact_held() -> bool:
	return Input.is_action_pressed(&"interact")


func _read_show_pickups_held() -> bool:
	return Input.is_action_pressed(&"show_pickups")


func _read_cycle_pickup_pressed() -> bool:
	return Input.is_action_just_pressed(&"cycle_pickup")


func _read_aim() -> Variant:
	var stick := Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down")
	if stick.length() >= stick_deadzone:
		aim_device = AimDevice.STICK
		return MovementComponent.input_to_world(stick, get_view_yaw())
	if aim_device == AimDevice.MOUSE:
		return _mouse_aim()
	return null


func _mouse_aim() -> Variant:
	if not is_inside_tree() or aim_origin == null:
		return null
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var aim := aim_from_screen(
		camera, get_viewport().get_mouse_position(), aim_origin.global_position
	)
	return aim if aim.length_squared() > 0.0001 else null
