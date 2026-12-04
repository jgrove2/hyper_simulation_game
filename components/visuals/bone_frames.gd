class_name BoneFrames
extends RefCounted
## Places held and worn items (weapons, scabbards, shields) on a humanoid
## skeleton. Shared by WeaponVisualComponent and ShieldVisualComponent.
##
## Item data gives places in the character's own terms (along the hand, the
## character's front, its left). These helpers turn them into offsets under a
## BoneAttachment3D, worked out from the skeleton's rest pose, so they hold
## for any humanoid imported through the shared bone map. Pure functions.


## Wrist to knuckles (m) of the hand that item places are written for.
const REFERENCE_PALM := 0.095


## Adds a BoneAttachment3D named [param node_name] that follows [param bone].
static func attach(skeleton: Skeleton3D, bone: StringName, node_name: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = node_name
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	return attachment


## The first Skeleton3D under [param root], or null.
static func find_skeleton(root: Node3D) -> Skeleton3D:
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	return skeletons[0] as Skeleton3D if not skeletons.is_empty() else null


## Turns a target in model space into the offset under the bone's attachment.
## (A BoneAttachment3D sits at the bone's pose in skeleton space.)
static func bone_offset(
	root: Node3D, skeleton: Skeleton3D, bone: int, target: Transform3D
) -> Transform3D:
	var skel := _skeleton_in_model(root, skeleton)
	var rest := skeleton.get_bone_global_rest(bone)
	return rest.affine_inverse() * skel.affine_inverse() * target


## Hand frame (T-pose rest): x along the hand, y the character's front (+Z of
## the model), z = x cross y, at the hand bone; then [param position] and
## [param rotation_degrees] (Godot YXZ order) in it.
static func hand_target(
	root: Node3D, skeleton: Skeleton3D, bone: int, position: Vector3, rotation_degrees: Vector3
) -> Transform3D:
	var rest := _bone_rest_in_model(root, skeleton, bone)
	# Along the arm into the hand (forearm -> hand), which in the T-pose is
	# also along the hand; the bone's own axes depend on the import.
	var along := rest.basis.y.normalized()
	var parent := skeleton.get_bone_parent(bone)
	if parent >= 0:
		var from_parent := rest.origin - _bone_rest_in_model(root, skeleton, parent).origin
		if from_parent.length() > 0.001:
			along = from_parent.normalized()
	var front := (Vector3.BACK - along * along.dot(Vector3.BACK)).normalized()
	var frame := Transform3D(Basis(along, front, along.cross(front)), rest.origin)
	# Places are given for a hand REFERENCE_PALM long (wrist to knuckles,
	# void_male); smaller hands hold things proportionally closer.
	var scale := 1.0
	for child in skeleton.get_bone_children(bone):
		if String(skeleton.get_bone_name(child)).ends_with("HandMiddle1"):
			var knuckle := _bone_rest_in_model(root, skeleton, child).origin
			scale = rest.origin.distance_to(knuckle) / REFERENCE_PALM
	return frame * euler_transform(rotation_degrees, position * scale)


## Body frame: the model's own axes (x left, y up, z front) at the bone.
static func body_target(
	root: Node3D, skeleton: Skeleton3D, bone: int, position: Vector3, rotation_degrees: Vector3
) -> Transform3D:
	var rest := _bone_rest_in_model(root, skeleton, bone)
	return Transform3D(Basis.from_euler(rotation_degrees * (PI / 180.0)), rest.origin + position)


## A transform from [param rotation_degrees] (Godot YXZ order) and
## [param position].
static func euler_transform(rotation_degrees: Vector3, position: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(rotation_degrees * (PI / 180.0)), position)


## Rest transform of [param bone] in the model copy's space.
static func _bone_rest_in_model(root: Node3D, skeleton: Skeleton3D, bone: int) -> Transform3D:
	return _skeleton_in_model(root, skeleton) * skeleton.get_bone_global_rest(bone)


static func _skeleton_in_model(root: Node3D, skeleton: Skeleton3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var node: Node = skeleton
	while node != null and node != root:
		if node is Node3D:
			t = (node as Node3D).transform * t
		node = node.get_parent()
	return t
