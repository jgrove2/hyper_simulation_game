class_name BodyMotionModifier
extends SkeletonModifier3D
## Small procedural motion on top of the clips, so the body never stands
## frozen between them: breathing in the chest and shoulders, a slow sway of
## the spine, a lean into speeding up, slowing down and turning, and the
## head leading a turn. The head takes back most of the spine's lean so the
## gaze stays level. PixelModel works out the amounts each frame.
##
## Angles are radians in the model's space (front = +Z, as glTF):
## + pitch tips the top of the body forward, + roll tips it to the body's
## right, + yaw turns to the body's left.

## Spine bones that share the lean and sway, with each one's part.
const LEAN_BONES: Array[StringName] = [&"Spine", &"Chest", &"UpperChest"]
const LEAN_SHARES: Array[float] = [0.45, 0.35, 0.2]
## How much of the spine's lean the head turns back.
const HEAD_LEVELING := 0.6

## Lean of the spine (x = pitch, y = roll).
var lean: Vector2 = Vector2.ZERO
## Breath now, -1 (out) to 1 (in), and how far a full breath lifts the chest.
var breath: float = 0.0
var breath_angle: float = 0.0
## Head and neck turn.
var head_yaw: float = 0.0
## How much of all of it is applied, 0..1.
var weight: float = 1.0


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or weight <= 0.0:
		return
	var pitch := lean.x * weight
	var roll := lean.y * weight
	for i in LEAN_BONES.size():
		var share := LEAN_SHARES[i]
		_rotate(skeleton, LEAN_BONES[i], Vector3.RIGHT, pitch * share)
		_rotate(skeleton, LEAN_BONES[i], Vector3.BACK, roll * share)
	# Breathing in lifts the chest a little back and the shoulders up.
	var inhale := breath * breath_angle * weight
	_rotate(skeleton, &"Chest", Vector3.RIGHT, -inhale * 0.5)
	_rotate(skeleton, &"UpperChest", Vector3.RIGHT, -inhale * 0.5)
	# The left arm points along +X, the right along -X: lifting turns them
	# opposite ways about the front axis.
	_rotate(skeleton, &"LeftShoulder", Vector3.BACK, inhale * 0.8)
	_rotate(skeleton, &"RightShoulder", Vector3.BACK, -inhale * 0.8)
	_rotate(skeleton, &"Neck", Vector3.UP, head_yaw * weight * 0.4)
	_rotate(skeleton, &"Head", Vector3.UP, head_yaw * weight * 0.6)
	_rotate(skeleton, &"Head", Vector3.RIGHT, -(pitch - inhale) * HEAD_LEVELING)
	_rotate(skeleton, &"Head", Vector3.BACK, -roll * HEAD_LEVELING)


## Turns [param bone_name] by [param angle] about [param axis], an axis of
## the model's space, keeping whatever the clips and the bones above did.
static func _rotate(skeleton: Skeleton3D, bone_name: StringName, axis: Vector3, angle: float) -> void:
	if is_zero_approx(angle):
		return
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return
	var parent := skeleton.get_bone_parent(bone)
	var local_axis := axis
	if parent >= 0:
		local_axis = (skeleton.get_bone_global_pose(parent).basis.inverse() * axis).normalized()
	skeleton.set_bone_pose_rotation(
		bone, Quaternion(local_axis, angle) * skeleton.get_bone_pose_rotation(bone)
	)
