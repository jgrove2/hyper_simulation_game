extends SkeletonModifier3D
## Keeps the support hand on the shaft after the animation and torso modifiers.

var model: PixelModel
var weapon_node: Node3D
var main_hand: int
var support_grip: Transform3D
var wrist_to_grip: Transform3D

var _left_arm: PackedInt32Array
var _right_arm: PackedInt32Array


func _ready() -> void:
	var skeleton := get_skeleton()
	_left_arm = _arm(skeleton, "Left")
	_right_arm = _arm(skeleton, "Right")


func _process_modification() -> void:
	if (
		not is_instance_valid(weapon_node) or model.is_ragdolling()
		or -1 in _left_arm or -1 in _right_arm
	):
		return
	var skeleton := get_skeleton()
	var right := skeleton.get_bone_global_pose(main_hand)
	var left_offset := weapon_node.transform * support_grip * wrist_to_grip.affine_inverse()
	var target := right * left_offset
	var shoulder := skeleton.get_bone_global_pose(_left_arm[0]).origin
	var elbow := skeleton.get_bone_global_pose(_left_arm[1]).origin
	var wrist := skeleton.get_bone_global_pose(_left_arm[2]).origin
	var reach := (shoulder.distance_to(elbow) + elbow.distance_to(wrist)) * 0.96
	var extension := target.origin - shoulder
	if extension.length() > reach:
		# Bring the weapon in when the support arm would have to let go.
		right.origin += extension.limit_length(reach) - extension
		_solve_arm(skeleton, _right_arm, right, Vector3(-0.45, -0.65, 0))
		target = skeleton.get_bone_global_pose(main_hand) * left_offset
	_solve_arm(skeleton, _left_arm, target, Vector3(0.45, -0.65, 0))


func _arm(skeleton: Skeleton3D, side: String) -> PackedInt32Array:
	return PackedInt32Array([
		skeleton.find_bone(side + "UpperArm"),
		skeleton.find_bone(side + "LowerArm"),
		skeleton.find_bone(side + "Hand"),
	])


func _solve_arm(
	skeleton: Skeleton3D, arm: PackedInt32Array, target: Transform3D, elbow_bias: Vector3
) -> void:
	var upper := skeleton.get_bone_global_pose(arm[0]).origin
	var elbow := skeleton.get_bone_global_pose(arm[1]).origin
	var wrist := skeleton.get_bone_global_pose(arm[2]).origin
	var upper_length := upper.distance_to(elbow)
	var lower_length := elbow.distance_to(wrist)
	var reach := target.origin - upper
	var along := reach.normalized()
	var distance := clampf(
		reach.length(), absf(upper_length - lower_length) + 0.001,
		(upper_length + lower_length) * 0.999
	)

	# Favor the animator's elbow position, with a downward and outward bias.
	var bend := (elbow - upper).normalized() + elbow_bias
	var pole := (bend - along * bend.dot(along)).normalized()
	var projection := (
		(upper_length * upper_length + distance * distance - lower_length * lower_length)
		/ (2.0 * distance)
	)
	var height := sqrt(maxf(upper_length * upper_length - projection * projection, 0.0))
	var elbow_target := upper + along * projection + pole * height
	_aim(skeleton, arm[0], arm[1], elbow_target)
	_aim(skeleton, arm[1], arm[2], upper + along * distance)
	var parent_rotation := skeleton.get_bone_global_pose(arm[1]).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(
		arm[2], parent_rotation.inverse() * target.basis.get_rotation_quaternion()
	)


func _aim(skeleton: Skeleton3D, bone: int, child: int, target: Vector3) -> void:
	var pose := skeleton.get_bone_global_pose(bone)
	var direction := (skeleton.get_bone_global_pose(child).origin - pose.origin).normalized()
	var turn := Quaternion(direction, (target - pose.origin).normalized())
	var parent := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone))
	skeleton.set_bone_pose_rotation(
		bone, parent.basis.get_rotation_quaternion().inverse() * turn * pose.basis.get_rotation_quaternion()
	)
