class_name PlayerController
extends EntityController
## Controller driven by the player's devices: WASD / left stick to
## move, relative to the camera rig's yaw. The CameraRig turns the view with
## the mouse or right stick; the body turns with it while it is moving or in
## combat (weapon in hand, attacking or blocking) and otherwise stays put,
## so the camera can look around it.

@export var camera_rig: CameraRig
## The body that is steered. Defaults to the parent.
@export var body: Node3D


func _ready() -> void:
	if body == null and get_parent() is Node3D:
		body = get_parent()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_hood"):
		var fighter := body as VoidCreature
		if fighter != null and fighter.is_node_ready() and fighter.clothing.has_hood():
			fighter.clothing.toggle_hood()
			get_viewport().set_input_as_handled()


func get_view_yaw() -> float:
	if camera_rig != null:
		return camera_rig.yaw
	return super()


## Whether the body is fighting: a weapon in hand (or on its way there), a
## swing or parry under way, or attack or block held (fists are never drawn).
func is_in_combat() -> bool:
	if is_attack_held() or is_block_held():
		return true
	var fighter := body as VoidCreature
	if fighter == null or not fighter.is_node_ready():
		return false
	return (
		fighter.fists_up
		or fighter.weapon_visual.drawn
		or fighter.weapon_visual.is_drawing()
		or fighter.attack.is_busy()
		or fighter.parry.is_busy()
	)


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


## The camera's ground direction while moving or fighting; null (don't turn)
## while standing at ease.
func _read_aim() -> Variant:
	if get_move_input() == Vector2.ZERO and not is_in_combat():
		return null
	return Vector3.FORWARD.rotated(Vector3.UP, get_view_yaw())
