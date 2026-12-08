class_name FistModifier
extends SkeletonModifier3D
## Folds the void creature's mitten hands into fists.
##
## Each hand has one finger chain (Mixamo's HandMiddle1 and, for the outer
## half of the fingers, HandMiddle4), left unmapped by the humanoid bone map
## so no clip moves it and no animation can close it. This bends both bones
## toward the palm, by [member curl_degrees] and [member tip_curl_degrees]
## times the side's amount (0 open, 1 fist), on top of whatever the clips do.
## PixelModel sets the amounts.

## How far a full fist bends the fingers toward the palm.
@export var curl_degrees: float = 95.0
## How far a full fist folds the outer half of the fingers back over the palm.
@export var tip_curl_degrees: float = 85.0

## Curl per side, 0..1. Keys: &"Left", &"Right".
var amounts: Dictionary = {&"Left": 0.0, &"Right": 0.0}
## How far an open hand is curled anyway (0..1 of a fist): a relaxed hand,
## not one flat with the fingers straight out. PixelModel sets it (a little
## more while jogging).
var relaxed: float = 0.0
## Sides whose fist is round something (a hilt, a shield handle): their
## fingers curl only as far as grip_curl_degrees, so they wrap it instead of
## folding into the palm. Keys: &"Left", &"Right".
var gripping: Dictionary = {&"Left": false, &"Right": false}
## Finger and outer-finger bend of a hand round a handle.
@export var grip_curl_degrees: float = 82.0
@export var grip_tip_curl_degrees: float = 100.0
## Where a closed thumb points, as parts of (along the hand, towards the
## character's back, down from the T-pose palm).
@export var thumb_closed: Vector3 = Vector3(0.75, 0.2, 0.6)
## How far a relaxed open hand's thumb goes towards closed.
@export_range(0.0, 1.0) var thumb_relaxed: float = 0.2

## Side -> finger bone index (-1 when missing).
var _bones: Dictionary[StringName, int] = {}
## Side -> curl axis in the finger bone's own space.
var _axes: Dictionary[StringName, Vector3] = {}
## Side -> outer finger bone index (-1 when missing).
var _tips: Dictionary[StringName, int] = {}
## Side -> curl axis in the outer bone's own space.
var _tip_axes: Dictionary[StringName, Vector3] = {}


static func _bend(skeleton: Skeleton3D, bone: int, axis: Vector3, degrees: float) -> void:
	var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, rest * Quaternion(axis, deg_to_rad(degrees)))


## In the T-pose rest the fingers point out along the arm and the palm faces
## down, so a fist turns the fingers about (along x down). Returned in the
## bone's local space.
static func _curl_axis(skeleton: Skeleton3D, bone: int) -> Vector3:
	var rest := skeleton.get_bone_global_rest(bone)
	var parent := skeleton.get_bone_parent(bone)
	var along := rest.basis.y
	if parent >= 0:
		var from_parent := rest.origin - skeleton.get_bone_global_rest(parent).origin
		if from_parent.length() > 0.001:
			along = from_parent
	along.y = 0.0
	along = along.normalized()
	var axis_model := along.cross(Vector3.DOWN).normalized()
	return (rest.basis.inverse() * axis_model).normalized()


func _process_modification() -> void:
	apply_fists()


## Also used after manually seeking a pose in Weapon Intake.
func apply_fists() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for side: StringName in amounts:
		var amount := lerpf(relaxed, 1.0, amounts[side])
		var bone := _bone(skeleton, side)
		if bone < 0:
			continue
		var held: bool = gripping[side]
		var curl := grip_curl_degrees if held else curl_degrees
		var tip_curl := grip_tip_curl_degrees if held else tip_curl_degrees
		# An open (relaxed) hand curls the same whether or not it last held.
		var closed: float = amounts[side]
		curl = lerpf(curl_degrees, curl, closed)
		tip_curl = lerpf(tip_curl_degrees, tip_curl, closed)
		_bend(skeleton, bone, _axes[side], curl * amount)
		if _tips[side] >= 0:
			_bend(skeleton, _tips[side], _tip_axes[side], tip_curl * amount)
		_close_thumb(skeleton, side, lerpf(relaxed * thumb_relaxed, 1.0, closed))


## Swings the thumb from its rest direction towards thumb_closed.
func _close_thumb(skeleton: Skeleton3D, side: StringName, amount: float) -> void:
	var base := skeleton.find_bone("mixamorig_%sHandThumb1" % side)
	var outer := skeleton.find_bone("mixamorig_%sHandThumb2" % side)
	if base < 0 or outer < 0:
		return
	var parent := skeleton.get_bone_parent(base)
	var hand := skeleton.get_bone_global_rest(parent).origin
	var along := hand - skeleton.get_bone_global_rest(skeleton.get_bone_parent(parent)).origin
	along.y = 0.0
	along = along.normalized()
	var target := (
		along * thumb_closed.x + Vector3.FORWARD * thumb_closed.y + Vector3.DOWN * thumb_closed.z
	).normalized()
	var rest := skeleton.get_bone_global_rest(base)
	var from := (skeleton.get_bone_global_rest(outer).origin - rest.origin).normalized()
	var turn := Quaternion.IDENTITY.slerp(Quaternion(from, target), amount)
	var parent_rest := skeleton.get_bone_global_rest(parent).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(
		base, parent_rest.inverse() * turn * rest.basis.get_rotation_quaternion()
	)
	# Fold the last thumb joint back towards the finger pads around the handle.
	# The base joint alone leaves the end of the thumb sticking past the grip.
	if gripping[side]:
		var outer_rest := skeleton.get_bone_global_rest(outer).basis.get_rotation_quaternion()
		var pad_direction := (along * 0.7 + Vector3.FORWARD * 0.65 + Vector3.UP * 0.25).normalized()
		var fold := Quaternion(turn * from, pad_direction)
		var axis_frame := turn * outer_rest
		var local_fold := axis_frame.inverse() * fold * axis_frame
		var outer_local := skeleton.get_bone_rest(outer).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(
			outer, outer_local * Quaternion.IDENTITY.slerp(local_fold, amounts[side])
		)


## The finger bone of [param side] ("Left" or "Right"), or -1.
func _bone(skeleton: Skeleton3D, side: StringName) -> int:
	if _bones.has(side):
		return _bones[side]
	var bone := -1
	for bone_name: String in [
		"mixamorig_%sHandMiddle1" % side,
		"mixamorig:%sHandMiddle1" % side,
		"%sMiddleProximal" % side
	]:
		bone = skeleton.find_bone(bone_name)
		if bone >= 0:
			break
	_bones[side] = bone
	if bone >= 0:
		_axes[side] = _curl_axis(skeleton, bone)
		var children := skeleton.get_bone_children(bone)
		_tips[side] = children[0] if not children.is_empty() else -1
		if _tips[side] >= 0:
			_tip_axes[side] = _curl_axis(skeleton, _tips[side])
	return bone
