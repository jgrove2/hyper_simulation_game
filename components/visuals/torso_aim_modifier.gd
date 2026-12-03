class_name TorsoAimModifier
extends SkeletonModifier3D
## Turns the chest and head to where an action wants them, whatever the hips do.
##
## Actions only move the upper body, so the torso hangs off the hips of
## whatever locomotion plays underneath, which sway and turn (a strafe most of
## all). Without this a swing would go where the hips point. The yaw of the
## chest (by the line of the shoulders) is brought to [member chest_yaw],
## spread over the spine bones, then that of the head to [member head_yaw]
## over the neck and head. Lean and bob are left alone.
## PixelModel sets the yaws and the weight, which follows the action's blend.

## The spine never turns more than this to make up the difference.
@export var max_turn_degrees: float = 75.0

## Yaws in the model's space, radians: 0 = the model's forward, + = its left.
var chest_yaw: float = 0.0
var head_yaw: float = 0.0
## How much of the correction is applied, 0..1.
var weight: float = 0.0

const SPINE: Array[StringName] = [&"Spine", &"Chest", &"UpperChest"]
const NECK: Array[StringName] = [&"Neck", &"Head"]


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or weight <= 0.0:
		return
	_turn(skeleton, SPINE, chest_yaw)
	_turn(skeleton, NECK, head_yaw)


## Yaw of [param basis] by its left-right axis: unlike the front, it stays
## level when the body leans forward or back.
static func yaw_of(basis: Basis) -> float:
	return atan2(-basis.x.z, basis.x.x)


## Yaw the [param bones] chain's last bone has now, in the model's space.
static func get_yaw(skeleton: Skeleton3D, bones: Array[StringName]) -> float:
	var bone := skeleton.find_bone(bones[-1])
	if bone < 0:
		return 0.0
	# The rest faces the front, whatever its axes.
	return yaw_of(
		(
			skeleton.get_bone_global_pose(bone).basis
			* skeleton.get_bone_global_rest(bone).basis.inverse()
		)
	)


func _turn(skeleton: Skeleton3D, bones: Array[StringName], target: float) -> void:
	var chain: Array[int] = []
	for bone_name in bones:
		var bone := skeleton.find_bone(bone_name)
		if bone >= 0:
			chain.append(bone)
	if chain.is_empty():
		return
	var limit := deg_to_rad(max_turn_degrees)
	var turn := (
		clampf(angle_difference(get_yaw(skeleton, bones), target), -limit, limit)
		* weight
		/ chain.size()
	)
	for bone in chain:
		# A turn about the model's up axis, in the parent's space. (The parent
		# pose already holds the part given to the bones below.)
		var parent := skeleton.get_bone_parent(bone)
		var up := Vector3.UP
		if parent >= 0:
			up = (skeleton.get_bone_global_pose(parent).basis.inverse() * Vector3.UP).normalized()
		skeleton.set_bone_pose_rotation(
			bone, Quaternion(up, turn) * skeleton.get_bone_pose_rotation(bone)
		)
