class_name FacingComponent
extends Node
## Which way an entity faces: one of 4 world directions (for sprites) plus
## the exact aim vector (for the ground ring and, later, attack aiming).
##
## World convention: NORTH is -Z (Godot forward). Directions are stored as
## multiples of 90 degrees of yaw, counter-clockwise seen from above, so
## NORTH=0, WEST=1, SOUTH=2, EAST=3.

signal facing_changed(direction: Direction)

enum Direction { NORTH, WEST, SOUTH, EAST }
## Which side of the character the camera sees.
enum View { BACK, LEFT, FRONT, RIGHT }

const VIEW_NAMES: Array[StringName] = [&"up", &"left", &"down", &"right"]

@export var facing: Direction = Direction.SOUTH
## Facing locked (during a swing the player can move but not turn).
var locked: bool = false
## Last aim direction on the ground plane, unit length.
var aim_vector: Vector3 = Vector3.BACK


## Yaw in radians that turns -Z into [param v] around +Y.
static func yaw_of(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


static func direction_to_vector(direction: Direction) -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, direction * PI / 2.0)


## Nearest of the 4 directions to [param v]. Exact diagonals keep
## [param current] when it is one of the two candidates.
static func snap(v: Vector3, current: Direction) -> Direction:
	var steps := yaw_of(v) / (PI / 2.0)
	var nearest := int(roundf(steps))
	if is_equal_approx(absf(steps - floorf(steps)), 0.5):
		var a := posmod(int(floorf(steps)), 4)
		var b := posmod(int(ceilf(steps)), 4)
		if current == a or current == b:
			return current
	return posmod(nearest, 4) as Direction


## Which side of the character a camera with [param camera_yaw] sees.
static func view_from(direction: Direction, camera_yaw: float) -> View:
	var camera_steps := int(roundf(camera_yaw / (PI / 2.0)))
	return posmod(direction - camera_steps, 4) as View


## Points the entity along a ground-plane vector (movement or aim).
func face_towards(world_vector: Vector3) -> void:
	var flat := Vector3(world_vector.x, 0.0, world_vector.z)
	if flat.length_squared() < 0.0001 or locked:
		return
	aim_vector = flat.normalized()
	var new_facing := snap(aim_vector, facing)
	if new_facing != facing:
		facing = new_facing
		facing_changed.emit(facing)


func get_view(camera_yaw: float) -> View:
	return view_from(facing, camera_yaw)


func get_view_name(camera_yaw: float) -> StringName:
	return VIEW_NAMES[get_view(camera_yaw)]
