class_name CameraRig
extends Node3D
## Over-the-shoulder third-person camera. Follows a target, turns freely with
## the mouse or right stick and zooms (mouse wheel, D-pad up/down). Walls and
## the ground pull the camera in so it never ends up behind them.
##
## The rig captures the mouse while the game runs and lets it go while the
## tree is paused (menus, death screen) or the rig leaves the tree. The rig
## only turns the view; whether the player turns with it is up to
## PlayerController.
##
## While [member lock_target] is set (the player's lock-on), the rig keeps
## turning to look from the player towards it. The mouse or stick can still
## look away for a moment; the rig swings back once they stop.
##
## Structure: CameraRig (yaw, follows target) > Pitch > Camera3D (pushed to
## the shoulder along +X and back along +Z by the zoom distance).

## Physics layer the camera can't pass through ("world").
const WORLD_MASK := 1

@export var target: Node3D
## Higher = tighter follow. 0 = no lag.
@export var follow_speed: float = 18.0
## Degrees looking down; negative looks up.
@export_range(-60.0, 89.0) var pitch_degrees: float = 30.0
@export var pitch_min: float = -5.0
@export var pitch_max: float = 70.0
@export var zoom_min: float = 2.0
@export var zoom_max: float = 14.0
@export var zoom_step: float = 1.0
## Starts fairly close, over the character; the wheel pulls back to zoom_max.
@export var zoom_distance: float = 5.0
@export var zoom_ease_speed: float = 10.0
## Height above the target's origin the camera looks at.
@export var look_height: float = 1.4
## How far right of the target the camera sits (negative = left shoulder).
@export var shoulder_offset: float = 0.6
## Degrees turned per pixel of mouse movement.
@export var mouse_sensitivity: float = 0.15
## Degrees per second at full right stick.
@export var stick_turn_speed: float = 150.0
## Gap kept between the camera and what blocks it.
@export var collision_margin: float = 0.2
@export var handle_input: bool = true

@export_group("Lock-on")
## How fast the view turns to a locked target (higher = snappier).
@export var lock_turn_speed: float = 5.0
## Seconds after the player last looked around before the view swings back
## to the locked target.
@export var lock_look_grace: float = 0.6

@export_group("Shake")
## Hits shake the camera (HitEffectsComponent calls add_shake).
@export var shake_enabled: bool = true
## Furthest the camera moves at full shake, in metres.
@export var shake_offset: float = 0.08
## Most roll at full shake, in degrees.
@export var shake_roll: float = 1.2
## Shake lost per second (1 = a full shake lasts a second).
@export var shake_decay: float = 3.5
## Shake frequency.
@export var shake_speed: float = 28.0
## Hits within this distance of the target shake fully...
@export var shake_near: float = 4.0
## ...and none past this one.
@export var shake_far: float = 14.0

var target_zoom: float = 5.0
## Which way the camera looks around +Y, radians (0 = north, -Z).
var yaw: float = 0.0
## Current shake, 0..1. The camera moves by its square, so small hits stay
## small.
var trauma: float = 0.0
## Creature the view keeps turning towards, or null (the player's lock-on).
var lock_target: Node3D = null

## Seconds left before the view swings back to the lock target.
var _look_grace_left: float = 0.0

var _shake_time: float = 0.0
var _shake_noise: FastNoiseLite

@onready var pitch: Node3D = $Pitch
@onready var camera: Camera3D = $Pitch/Camera3D


func _ready() -> void:
	add_to_group(&"camera_shake")
	_shake_noise = FastNoiseLite.new()
	_shake_noise.frequency = 1.0
	target_zoom = clampf(zoom_distance, zoom_min, zoom_max)
	zoom_distance = target_zoom
	_apply_view()
	snap_to_target()
	_capture_mouse(true)


func _exit_tree() -> void:
	_capture_mouse(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_capture_mouse(false)
	elif what == NOTIFICATION_UNPAUSED:
		_capture_mouse(true)


## Mouse look is read before the GUI, which would otherwise swallow motion
## over whatever sits under the captured (centred) pointer.
func _input(event: InputEvent) -> void:
	if not handle_input or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var motion := (event as InputEventMouseMotion).screen_relative
		look(motion * mouse_sensitivity)
		if absf(motion.x) > 2.0:
			_look_grace_left = lock_look_grace


func _unhandled_input(event: InputEvent) -> void:
	if not handle_input:
		return
	if event.is_action_pressed(&"zoom_in"):
		zoom_by(-zoom_step)
	elif event.is_action_pressed(&"zoom_out"):
		zoom_by(zoom_step)


func _process(delta: float) -> void:
	if handle_input:
		var stick := Input.get_vector(&"aim_left", &"aim_right", &"aim_up", &"aim_down")
		if stick != Vector2.ZERO:
			look(stick * stick_turn_speed * delta)
			if absf(stick.x) > 0.2:
				_look_grace_left = lock_look_grace
	_follow(delta)
	_turn_to_lock(delta)
	if not is_equal_approx(zoom_distance, target_zoom):
		zoom_distance = lerpf(zoom_distance, target_zoom, minf(zoom_ease_speed * delta, 1.0))
		if absf(zoom_distance - target_zoom) < 0.01:
			zoom_distance = target_zoom
	_shake_time += delta
	trauma = maxf(trauma - shake_decay * delta, 0.0)
	_apply_view()


## Turns the view by [param degrees]: x = to the right, y = downwards (the
## way the mouse moves).
func look(degrees: Vector2) -> void:
	yaw = wrapf(yaw - deg_to_rad(degrees.x), -PI, PI)
	pitch_degrees = clampf(pitch_degrees + degrees.y, pitch_min, pitch_max)
	_apply_view()


## Ground direction the camera looks along, unit length.
func get_forward() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, yaw)


## Shakes the camera for a blow of [param amount] (0..1) at [param origin]
## (world), less the further it is from the target.
func add_shake(amount: float, origin: Vector3) -> void:
	if not shake_enabled or amount <= 0.0:
		return
	var from := target.global_position if target != null and target.is_inside_tree() else global_position
	var distance := from.distance_to(origin)
	var falloff := 1.0 - clampf((distance - shake_near) / maxf(shake_far - shake_near, 0.001), 0.0, 1.0)
	trauma = clampf(trauma + amount * falloff, 0.0, 1.0)


## How far the shake moves the camera now (local x, y) and rolls it (radians).
func get_shake() -> Vector3:
	if trauma <= 0.0 or _shake_noise == null:
		return Vector3.ZERO
	var power := trauma * trauma
	var t := _shake_time * shake_speed
	return Vector3(
		_shake_noise.get_noise_2d(t, 0.0) * shake_offset * power,
		_shake_noise.get_noise_2d(0.0, t) * shake_offset * power,
		deg_to_rad(_shake_noise.get_noise_2d(t, 100.0) * shake_roll * power)
	)


## Yaw that points the camera itself (out on the shoulder) at
## [member lock_target], or null when there is no usable target. Aiming from
## the camera rather than the rig keeps the target in the middle of the
## screen and the player off to the side, not in front of it.
func get_lock_yaw() -> Variant:
	if lock_target == null or not is_instance_valid(lock_target) or not lock_target.is_inside_tree():
		return null
	var to := lock_target.global_position - global_position
	to.y = 0.0
	var distance := to.length()
	if distance < 0.1:
		return null
	# Turned left by this much, the target sits straight ahead of a camera
	# that is [code]side[/code] metres right of the rig.
	var side := camera.position.x if camera != null else shoulder_offset
	return atan2(-to.x, -to.z) + asin(clampf(side / distance, -1.0, 1.0))


func _turn_to_lock(delta: float) -> void:
	_look_grace_left = maxf(_look_grace_left - delta, 0.0)
	var goal: Variant = get_lock_yaw()
	if goal == null or _look_grace_left > 0.0:
		return
	yaw = wrapf(lerp_angle(yaw, goal, 1.0 - exp(-lock_turn_speed * delta)), -PI, PI)


func zoom_by(amount: float) -> void:
	target_zoom = clampf(target_zoom + amount, zoom_min, zoom_max)


func snap_to_target() -> void:
	if target != null:
		global_position = target.global_position + Vector3.UP * look_height


func _follow(delta: float) -> void:
	if target == null:
		return
	var goal := target.global_position + Vector3.UP * look_height
	if follow_speed <= 0.0:
		global_position = goal
	else:
		global_position = global_position.lerp(goal, minf(follow_speed * delta, 1.0))


func _apply_view() -> void:
	if pitch == null:
		return
	rotation.y = yaw
	pitch.rotation.x = -deg_to_rad(pitch_degrees)
	camera.position = Vector3(shoulder_offset, 0.0, zoom_distance) * _clear_fraction()
	var shake := get_shake()
	camera.position += Vector3(shake.x, shake.y, 0.0)
	camera.rotation.z = shake.z


## How much of the way from the pivot to its place the camera can go before
## something of the world is in the way (1 = all of it). Bodies don't count.
func _clear_fraction() -> float:
	if not is_inside_tree():
		return 1.0
	var offset := pitch.global_basis * Vector3(shoulder_offset, 0.0, zoom_distance)
	var length := offset.length()
	if length <= 0.0:
		return 1.0
	var from := global_position
	var query := PhysicsRayQueryParameters3D.create(
		from, from + offset * (1.0 + collision_margin / length), WORLD_MASK
	)
	var skipped: Array[RID] = []
	for node in get_tree().get_nodes_in_group(&"creature"):
		if node is CollisionObject3D:
			skipped.append((node as CollisionObject3D).get_rid())
	query.exclude = skipped
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return 1.0
	var distance := from.distance_to(hit.position) - collision_margin
	return clampf(distance / length, 0.05, 1.0)


func _capture_mouse(on: bool) -> void:
	if handle_input:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
