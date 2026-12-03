class_name CameraRig
extends Node3D
## Third-person perspective camera that follows a target with lag, snaps its
## yaw in 90-degree steps (Q/E, D-pad left/right) and zooms (mouse wheel,
## D-pad up/down). Rotation and zoom both ease.
##
## Structure: CameraRig (yaw, follows target) > Pitch > Camera3D (pulled
## back along +Z by the zoom distance).

signal rotated(yaw_steps: int)

@export var target: Node3D
## Higher = tighter follow. 0 = no lag.
@export var follow_speed: float = 8.0
@export_range(10.0, 89.0) var pitch_degrees: float = 35.0
@export var zoom_min: float = 6.0
@export var zoom_max: float = 14.0
@export var zoom_step: float = 1.0
@export var zoom_distance: float = 10.0
@export var rotate_duration: float = 0.2
@export var zoom_ease_speed: float = 10.0
## Height above the target's origin the camera looks at.
@export var look_height: float = 0.7
@export var handle_input: bool = true

## Rotation target in 90-degree steps (any integer; 1 = +90 degrees).
var yaw_steps: int = 0
var target_zoom: float = 10.0
## Unwrapped yaw the rig is showing right now. Kept separately because
## reading rotation.y back from the transform wraps it into -PI..PI, which
## made a tween from the wrapped value spin the long way round.
var current_yaw: float = 0.0

var _yaw_tween: Tween

@onready var pitch: Node3D = $Pitch
@onready var camera: Camera3D = $Pitch/Camera3D


func _ready() -> void:
	target_zoom = clampf(zoom_distance, zoom_min, zoom_max)
	zoom_distance = target_zoom
	_apply_pitch_and_zoom()
	snap_to_target()


func _unhandled_input(event: InputEvent) -> void:
	if not handle_input:
		return
	if event.is_action_pressed(&"camera_rotate_left"):
		rotate_step(1)
	elif event.is_action_pressed(&"camera_rotate_right"):
		rotate_step(-1)
	elif event.is_action_pressed(&"zoom_in"):
		zoom_by(-zoom_step)
	elif event.is_action_pressed(&"zoom_out"):
		zoom_by(zoom_step)


func _process(delta: float) -> void:
	_follow(delta)
	if not is_equal_approx(zoom_distance, target_zoom):
		zoom_distance = lerpf(zoom_distance, target_zoom, minf(zoom_ease_speed * delta, 1.0))
		if absf(zoom_distance - target_zoom) < 0.01:
			zoom_distance = target_zoom
		_apply_pitch_and_zoom()


## Yaw the rig is rotating to, in radians.
func get_target_yaw() -> float:
	return yaw_steps * PI / 2.0


## Yaw sprites should use: the snapped target, so frames flip once per turn.
func get_view_yaw() -> float:
	return get_target_yaw()


func rotate_step(direction: int) -> void:
	yaw_steps += direction
	if _yaw_tween != null:
		_yaw_tween.kill()
	if rotate_duration <= 0.0 or not is_inside_tree():
		_set_yaw(get_target_yaw())
	else:
		_yaw_tween = create_tween()
		(
			_yaw_tween
			. tween_method(_set_yaw, current_yaw, get_target_yaw(), rotate_duration)
			. set_trans(Tween.TRANS_SINE)
			. set_ease(Tween.EASE_OUT)
		)
	rotated.emit(yaw_steps)


func _set_yaw(yaw: float) -> void:
	current_yaw = yaw
	rotation.y = yaw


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


func _apply_pitch_and_zoom() -> void:
	if pitch == null:
		return
	pitch.rotation.x = -deg_to_rad(pitch_degrees)
	camera.position = Vector3(0.0, 0.0, zoom_distance)
