class_name MovementComponent
extends Node
## Ground movement for a CharacterBody3D, shared by the player and enemies.
##
## Callers give a 2D move input (x = right, y = down the screen, length 0..1,
## from a stick, keys or AI) and the camera yaw. Input is turned into a
## world direction relative to the camera, so "up" is always up the screen.
## Speed eases in and out over [member acceleration_time]. Exhausted stamina
## slows it.
## Root motion (RootMotionComponent) blends in by [member root_motion_weight]:
## at 1 the animation alone moves the body. [member time_scale] is the
## body's own clock (CombatHitStop): it slows this body's move and nothing else.
## A knock-back ([method push]) rides on top of both and dies away on its own.

signal started_moving
signal stopped_moving

@export var body: CharacterBody3D
@export var stamina: StaminaComponent
## Walking speed in metres per second. No running in v0.
@export var walk_speed: float = 3.5
## Seconds to reach full speed from standstill (and to stop).
@export var acceleration_time: float = 0.1
@export var gravity: float = 20.0
## How fast a knock-back dies away (per second of the body's time): a push
## of v m/s carries the body v / knockback_decay metres.
@export var knockback_decay: float = 9.0

## Multiplies the speed (blocking slows it).
var speed_multiplier: float = 1.0
## World velocity the playing animation's root motion asks for this step
## (real, already slowed by the body's clock) and how much it replaces the
## walking (0..1). Set by RootMotionComponent before each move().
var root_motion_velocity: Vector3 = Vector3.ZERO
var root_motion_weight: float = 0.0
## The body's own clock speed (1 = normal; a hit-stop drops it).
var time_scale: float = 1.0
var is_moving: bool = false
## Last non-zero world direction requested.
var move_direction: Vector3 = Vector3.ZERO
## The knock-back still carrying the body (world, m/s, flat).
var knockback_velocity: Vector3 = Vector3.ZERO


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


## Shoves the body by [param velocity] (world m/s; height ignored), on top
## of whatever pushes are still carrying it. It dies away by
## [member knockback_decay].
func push(velocity: Vector3) -> void:
	knockback_velocity += Vector3(velocity.x, 0.0, velocity.z)


## Drops any knock-back still carrying the body.
func clear_knockback() -> void:
	knockback_velocity = Vector3.ZERO


## Metres a push of [param speed] m/s carries the body in all.
func get_knockback_distance(speed: float) -> float:
	return speed / maxf(knockback_decay, 0.001)


## Moves the body one physics step of [param delta] seconds of its own time
## (already scaled by [member time_scale]). Returns the world move direction
## (zero when there is no input).
func move(input: Vector2, camera_yaw: float, delta: float) -> Vector3:
	var world_dir := input_to_world(input, camera_yaw)
	if world_dir.length_squared() > 0.0001:
		move_direction = world_dir.normalized()
	if body != null:
		var horizontal := compute_velocity(body.velocity, input, camera_yaw, delta)
		var scale := maxf(time_scale, 0.001)
		if root_motion_weight > 0.0:
			# body.velocity is kept at the body's own pace; the root motion
			# was measured on the slowed clock, so unslow it first.
			horizontal = horizontal.lerp(root_motion_velocity / scale, clampf(root_motion_weight, 0.0, 1.0))
		var vertical := body.velocity.y - gravity * delta if not body.is_on_floor() else 0.0
		# The knock-back rides on top for this step only: the walking keeps
		# its own pace underneath.
		var shove := knockback_velocity
		body.velocity = Vector3(horizontal.x + shove.x, vertical, horizontal.z + shove.z)
		if is_equal_approx(scale, 1.0):
			body.move_and_slide()
		else:
			# Slowed: move this step's share, keep the velocity's own pace.
			body.velocity *= scale
			body.move_and_slide()
			body.velocity /= scale
		body.velocity -= shove
	_decay_knockback(delta)
	_set_moving(world_dir.length_squared() > 0.0001)
	return world_dir


func _decay_knockback(delta: float) -> void:
	if knockback_velocity == Vector3.ZERO:
		return
	knockback_velocity *= exp(-knockback_decay * maxf(delta, 0.0))
	if knockback_velocity.length_squared() < 0.0004:
		knockback_velocity = Vector3.ZERO


func _set_moving(value: bool) -> void:
	if value == is_moving:
		return
	is_moving = value
	if value:
		started_moving.emit()
	else:
		stopped_moving.emit()
