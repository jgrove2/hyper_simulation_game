extends SkeletonModifier3D
## Keeps the support hand on the shaft after the animation and torso modifiers.
## When the shaft points away and the left arm can't reach its grip, the hand
## slides down the shaft toward the main hand (no nearer than MIN_HAND_GAP)
## before the weapon itself is drawn in.

## Closest the left hand slides to the main hand, metres along the shaft.
const MIN_HAND_GAP := 0.12

var model: PixelModel
var weapon_node: Node3D
var main_hand: int
var support_grip: Transform3D
var wrist_to_grip: Transform3D
## How far the left hand may slide down from support_grip (metres along the
## weapon's +Y), and how far it has now.
var max_slide: float = 0.0
var slide: float = 0.0

var _left_arm: PackedInt32Array
var _right_arm: PackedInt32Array


func _ready() -> void:
	var skeleton := get_skeleton()
	_left_arm = _arm(skeleton, "Left")
	_right_arm = _arm(skeleton, "Right")


func _process_modification() -> void:
	apply_grip()


## Also used by the intake preview after it poses the skeleton directly.
func apply_grip() -> void:
	if (
		not is_instance_valid(weapon_node) or (model != null and model.is_ragdolling())
		or -1 in _left_arm or -1 in _right_arm
	):
		return
	var skeleton := get_skeleton()
	var right := skeleton.get_bone_global_pose(main_hand)
	var shoulder := skeleton.get_bone_global_pose(_left_arm[0]).origin
	var elbow := skeleton.get_bone_global_pose(_left_arm[1]).origin
	var wrist := skeleton.get_bone_global_pose(_left_arm[2]).origin
	var reach := (shoulder.distance_to(elbow) + elbow.distance_to(wrist)) * 0.96
	var weapon_frame := weapon_node.transform
	var shaft := (right * weapon_frame).basis.y
	# Scale the grip's position along the weapon while keeping the wrist and
	# palm offset in the character's own units.
	var left_offset := (weapon_frame * support_grip).orthonormalized() * wrist_to_grip.affine_inverse()
	slide = slide_to_reach(
		(right * left_offset).origin,
		shaft, shoulder, reach, max_slide
	)
	left_offset.origin -= weapon_frame.basis.y * slide
	var target := right * left_offset
	var extension := target.origin - shoulder
	if extension.length() > reach:
		# Bring the weapon in when the support arm would have to let go.
		right.origin += extension.limit_length(reach) - extension
		_solve_arm(skeleton, _right_arm, right, Vector3(-0.45, -0.65, 0))
		target = skeleton.get_bone_global_pose(main_hand) * left_offset
	_solve_arm(skeleton, _left_arm, target, Vector3(0.45, -0.65, 0))


## How far (0..[param most]) a wrist at [param wrist] slides back along
## [param shaft] (one metre of the weapon's +Y) to come within [param reach]
## of [param shoulder]. [param most] when no slide reaches.
static func slide_to_reach(
	wrist: Vector3, shaft: Vector3, shoulder: Vector3, reach: float, most: float
) -> float:
	var out := wrist - shoulder
	if out.length_squared() <= reach * reach or most <= 0.0:
		return 0.0
	# |out - slide * shaft| = reach, the nearer root.
	var a := shaft.length_squared()
	var b := out.dot(shaft)
	var c := out.length_squared() - reach * reach
	var disc := b * b - a * c
	if disc < 0.0 or a <= 0.0:
		return most
	return clampf((b - sqrt(disc)) / a, 0.0, most)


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
