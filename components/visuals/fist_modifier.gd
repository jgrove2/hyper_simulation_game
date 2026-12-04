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
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for side: StringName in amounts:
		var amount := lerpf(relaxed, 1.0, amounts[side])
		var bone := _bone(skeleton, side)
		if bone < 0:
			continue
		_bend(skeleton, bone, _axes[side], curl_degrees * amount)
		if _tips[side] >= 0:
			_bend(skeleton, _tips[side], _tip_axes[side], tip_curl_degrees * amount)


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
