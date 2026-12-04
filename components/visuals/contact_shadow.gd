class_name ContactShadow
extends Node3D
## Soft dark patches on the ground under a PixelModel's body and each foot.
##
## The sun's shadow falls a long way off to one side, so nothing dark touched
## the ground where the feet stand and the black voids read as hovering. A
## wide faint patch sits under the hips and a small darker one under each
## foot, fading as the foot lifts, so steps press into the ground.
## Placed after the animation each frame (late process priority).

@export var model: PixelModel
## Radius (m) and darkness (0..1) of the patch under the body.
@export var body_radius: float = 0.34
@export_range(0.0, 1.0) var body_strength: float = 0.6
## Radius (m) and darkness of the patch under each foot when it is down.
@export var foot_radius: float = 0.15
@export_range(0.0, 1.0) var foot_strength: float = 0.85
## Foot height (m above its resting height) at which its patch is gone.
@export var foot_fade_height: float = 0.18
## Height above the body's origin the patches are drawn at.
@export var lift: float = 0.015

const FEET: Array[StringName] = [&"LeftFoot", &"RightFoot"]

var _skeleton: Skeleton3D
var _hips: int = -1
var _feet: Array[int] = []
var _foot_rest_heights: Array[float] = []
var _body_patch: MeshInstance3D
var _foot_patches: Array[MeshInstance3D] = []
var _material: ShaderMaterial


func _ready() -> void:
	process_priority = 100
	_material = ShaderMaterial.new()
	_material.shader = preload("res://components/visuals/contact_shadow.gdshader")
	_body_patch = _make_patch()
	for i in FEET.size():
		_foot_patches.append(_make_patch())
	if model != null:
		model.models_rebuilt.connect(_find_bones)
	_find_bones()


func _process(_delta: float) -> void:
	if _skeleton == null or not is_instance_valid(_skeleton):
		_find_bones()
		if _skeleton == null:
			return
	var ground := global_position.y + lift
	var shown := model == null or model.is_visible_in_tree()
	var hips := _bone_world(_hips)
	_place(_body_patch, hips, ground, body_radius, body_strength if shown else 0.0)
	for i in _feet.size():
		var foot := _bone_world(_feet[i])
		var height := foot.y - global_position.y - _foot_rest_heights[i]
		var fade := clampf(1.0 - height / maxf(foot_fade_height, 0.001), 0.0, 1.0)
		_place(_foot_patches[i], foot, ground, foot_radius, foot_strength * fade if shown else 0.0)


## The patches (body first, then the feet).
func get_patches() -> Array[MeshInstance3D]:
	var patches: Array[MeshInstance3D] = [_body_patch]
	patches.append_array(_foot_patches)
	return patches


func _find_bones() -> void:
	_skeleton = model.get_simulation_skeleton() if model != null else null
	_feet.clear()
	_foot_rest_heights.clear()
	if _skeleton == null:
		return
	_hips = _skeleton.find_bone(&"Hips")
	for bone_name in FEET:
		var bone := _skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		_feet.append(bone)
		_foot_rest_heights.append(_skeleton.get_bone_global_rest(bone).origin.y)


func _bone_world(bone: int) -> Vector3:
	if bone < 0:
		return global_position
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(bone).origin


func _place(patch: MeshInstance3D, at: Vector3, ground: float, radius: float, strength: float) -> void:
	patch.visible = strength > 0.001
	if not patch.visible:
		return
	patch.global_transform = Transform3D(
		Basis.from_scale(Vector3(radius * 2.0, 1.0, radius * 2.0)), Vector3(at.x, ground, at.z)
	)
	patch.set_instance_shader_parameter(&"strength", strength)


func _make_patch() -> MeshInstance3D:
	var patch := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	patch.mesh = plane
	patch.material_override = _material
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.top_level = true
	add_child(patch)
	return patch
