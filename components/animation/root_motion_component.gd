class_name RootMotionComponent
extends Node
## Moves a CharacterBody3D by the root motion of the action its PixelModel
## plays. Shared by the player and every humanoid NPC: neither knows where
## the motion comes from.
##
## PixelModel extracts it with AnimationTree.get_root_motion_position() (the
## clip's RootMotion track, see RootMotionBaker), turned by the model's own
## yaw into world space, so it follows wherever the body faces: the aim the
## player gives with the camera, mouse or stick, or the target an NPC's
## brain aims at. Each physics step [method apply] hands that motion to the
## MovementComponent as a velocity, and move_and_slide() moves the body with
## it: walls stop the step like any other move. With [member stop_at_ledges]
## a step that would carry the body off a ledge is dropped instead.
## How much the root motion wins over walking is PixelModel's
## get_root_motion_weight(): all of it while an action plants the feet, none
## while the legs jog.

## Root motion took over the body, or gave it back.
signal driving_changed(driving: bool)

@export var model: PixelModel
@export var movement: MovementComponent
@export var body: CharacterBody3D
## Drop a step whose landing has no floor under it (within ledge_drop).
@export var stop_at_ledges: bool = true
## Metres below the feet the floor may be and still count as floor.
@export var ledge_drop: float = 0.5
## Metres ahead of the body's centre the floor must reach (about the
## collider's radius), so the body stops with its feet still on the edge.
@export var ledge_margin: float = 0.25
## Physics layers that count as floor for the ledge check.
@export_flags_3d_physics var floor_mask: int = 1
## Weight under which root motion does not count as driving the body.
@export_range(0.0, 1.0) var driving_threshold: float = 0.05

## World metres of root motion applied by the last step.
var last_motion: Vector3 = Vector3.ZERO
## A step was dropped at a ledge in the last apply().
var stopped_at_ledge: bool = false
var _driving: bool = false


## Whether root motion is moving the body now (an action with root motion
## plays with its legs in).
func is_driving() -> bool:
	return _driving


## Takes the root motion gathered since the last step and gives it to the
## movement for this step of [param delta] (real, unscaled) seconds.
func apply(delta: float) -> void:
	if model == null or movement == null:
		return
	var motion := model.take_root_motion()
	var weight := model.get_root_motion_weight()
	motion.y = 0.0
	stopped_at_ledge = false
	if stop_at_ledges and motion != Vector3.ZERO and _is_ledge(motion):
		motion = Vector3.ZERO
		stopped_at_ledge = true
	last_motion = motion
	# The motion is already weighted; the weight decides how much of the
	# walking it replaces.
	movement.root_motion_velocity = motion / delta if delta > 0.0 else Vector3.ZERO
	movement.root_motion_weight = weight
	_set_driving(weight >= driving_threshold)


## Drops any root motion (death, stun, revive).
func clear() -> void:
	if model != null:
		model.take_root_motion()
	last_motion = Vector3.ZERO
	if movement != null:
		movement.root_motion_velocity = Vector3.ZERO
		movement.root_motion_weight = 0.0
	_set_driving(false)


func _set_driving(value: bool) -> void:
	if value == _driving:
		return
	_driving = value
	driving_changed.emit(value)


## True when the body stands on a floor now but there is none within
## [member ledge_drop] under the spot [param motion] would carry it to.
func _is_ledge(motion: Vector3) -> bool:
	if body == null or not body.is_inside_tree() or not body.is_on_floor():
		return false
	var space := body.get_world_3d().direct_space_state
	var to := body.global_position + motion + motion.normalized() * ledge_margin
	var query := PhysicsRayQueryParameters3D.create(
		to + Vector3.UP * 0.3, to + Vector3.DOWN * ledge_drop, floor_mask, [body.get_rid()]
	)
	return space.intersect_ray(query).is_empty()
