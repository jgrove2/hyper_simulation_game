class_name RagdollCarryModifier
extends SkeletonModifier3D
## Keeps bones outside the ragdoll's chains on the body that carries them,
## after the physical bones have moved it. The animal rigs' paws hang off IK
## root bones (IKFrontLeg.L and so on), not off the legs, so without this
## the paws stay planted where the creature died while the legs fall away.

## Carried bone -> [carrier bone, carried pose in the carrier's space].
var _carried: Dictionary = {}


## [param carried] follows [param carrier] from here on, as they lie now.
func carry(carried: int, carrier: int) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or carried < 0 or carrier < 0:
		return
	var offset := (
		skeleton.get_bone_global_pose(carrier).affine_inverse()
		* skeleton.get_bone_global_pose(carried)
	)
	_carried[carried] = [carrier, offset]


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for carried: int in _carried:
		var entry: Array = _carried[carried]
		skeleton.set_bone_global_pose(
			carried, skeleton.get_bone_global_pose(entry[0]) * (entry[1] as Transform3D)
		)
