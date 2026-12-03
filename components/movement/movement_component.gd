class_name MovementComponent
extends Node
## Ground movement for a CharacterBody3D, shared by the player and enemies.
##
## Callers give a 2D move input (x = right, y = down the screen, length 0..1,
## from a stick, keys or AI) and the camera yaw. Input is turned into a
## world direction relative to the camera, so "up" is always up the screen.
## Speed eases in and out over [member acceleration_time]. Exhausted stamina
## slows it.

signal started_moving
signal stopped_moving

@export var body: CharacterBody3D
@export var stamina: StaminaComponent
## Walking speed in metres per second. No running in v0.
@export var walk_speed: float = 3.5
## Seconds to reach full speed from standstill (and to stop).
@export var acceleration_time: float = 0.1
@export var gravity: float = 20.0

## Multiplies the speed (blocking slows it).
var speed_multiplier: float = 1.0
var is_moving: bool = false
## Last non-zero world direction requested.
var move_direction: Vector3 = Vector3.ZERO


## Camera-relative input to a world-space direction on the ground plane.
## Keeps analog magnitude, clamped to 1.
static func input_to_world(input: Vector2, camera_yaw: float) -> Vector3:
	var clamped := input.limit_length(1.0)
	return Vector3(clamped.x, 0.0, clamped.y).rotated(Vector3.UP, camera_yaw)


func get_max_speed() -> float:
	var multiplier := stamina.get_move_multiplier() if stamina != null else 1.0
	return walk_speed * multiplier * speed_multiplier


## New horizontal velocity after [param delta] seconds, without touching the
## body. Pure so it can be unit tested.
func compute_velocity(current: Vector3, input: Vector2, camera_yaw: float, delta: float) -> Vector3:
	var target := input_to_world(input, camera_yaw) * get_max_speed()
	var horizontal := Vector3(current.x, 0.0, current.z)
	if acceleration_time <= 0.0:
		return target
	var max_change := walk_speed / acceleration_time * delta
	return horizontal.move_toward(target, max_change)


## Moves the body one physics step. Returns the world move direction (zero
## when there is no input).
func move(input: Vector2, camera_yaw: float, delta: float) -> Vector3:
	var world_dir := input_to_world(input, camera_yaw)
	if world_dir.length_squared() > 0.0001:
		move_direction = world_dir.normalized()
	if body != null:
		var horizontal := compute_velocity(body.velocity, input, camera_yaw, delta)
		var vertical := body.velocity.y - gravity * delta if not body.is_on_floor() else 0.0
		body.velocity = Vector3(horizontal.x, vertical, horizontal.z)
		body.move_and_slide()
	_set_moving(world_dir.length_squared() > 0.0001)
	return world_dir


func _set_moving(value: bool) -> void:
	if value == is_moving:
		return
	is_moving = value
	if value:
		started_moving.emit()
	else:
		stopped_moving.emit()
