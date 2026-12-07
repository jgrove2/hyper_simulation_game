class_name PlayerController
extends EntityController
## Controller driven by the player's devices: WASD / left stick to
## move, relative to the camera rig's yaw. The CameraRig turns the view with
## the mouse or right stick; the body turns with it while it is moving or in
## combat (weapon in hand, attacking or blocking) and otherwise stays put,
## so the camera can look around it. While the LockOnComponent holds a
## target the body always faces it (so every swing goes its way) and the
## camera rig turns to keep it in view.

@export var camera_rig: CameraRig:
	set(value):
		camera_rig = value
		_sync_camera_lock()
## Optional target lock.
@export var lock_on: LockOnComponent
## The body that is steered. Defaults to the parent.
@export var body: Node3D


func _ready() -> void:
	if body == null and get_parent() is Node3D:
		body = get_parent()
	if lock_on != null:
		lock_on.target_changed.connect(func(_t: Creature) -> void: _sync_camera_lock())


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


## The locked target's direction; else the camera's ground direction while
## moving or fighting; null (don't turn) while standing at ease.
func _read_aim() -> Variant:
	var locked := get_lock_target()
	if locked != null and body != null:
		var to := locked.global_position - body.global_position
		to.y = 0.0
		if to.length_squared() > 0.0001:
			return to.normalized()
	if get_move_input() == Vector2.ZERO and not is_in_combat():
		return null
	return Vector3.FORWARD.rotated(Vector3.UP, get_view_yaw())


## The creature the lock is on, or null.
func get_lock_target() -> Creature:
	if lock_on == null or lock_on.target == null or not is_instance_valid(lock_on.target):
		return null
	return lock_on.target


func _sync_camera_lock() -> void:
	if camera_rig != null:
		camera_rig.lock_target = get_lock_target()
