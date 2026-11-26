class_name DirectionalSprite
extends Node3D
## Shows a 4-direction pixel character in the 3D world.
##
## Every AnimatedSprite3D child is a layer (body, legs, head, and later
## gear). All layers play the same animation, named "<state>_<view>", for
## example "walk_left" or "idle_down", where view comes from the facing and
## the camera's yaw. Layers must share frame counts per animation. A layer
## without the current animation (a swing layer while walking) is hidden.
##
## Layers billboard around Y only, so a camera looking down at angle p sees
## them squashed to cos(p) of their height. [member foreshortening_compensation]
## stretches this node's Y scale by 1/cos(p) so the art keeps its drawn
## proportions at any camera pitch (1 = full, 0 = off).

@export var facing: FacingComponent
@export_range(0.0, 1.0) var foreshortening_compensation: float = 1.0
## Overrides the camera yaw; otherwise the viewport's active camera is used.
var camera_yaw_override: Variant = null
## Overrides the camera pitch (radians looking down); otherwise the active camera's.
var camera_pitch_override: Variant = null

var state: StringName = &"idle"


func get_layers() -> Array[AnimatedSprite3D]:
	var layers: Array[AnimatedSprite3D] = []
	for child in get_children():
		if child is AnimatedSprite3D:
			layers.append(child)
	return layers


func get_camera_yaw() -> float:
	if camera_yaw_override != null:
		return camera_yaw_override
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera.global_rotation.y if camera != null else 0.0


## How far the camera looks down, in radians (0 = level, PI/2 = straight down).
func get_camera_pitch() -> float:
	if camera_pitch_override != null:
		return camera_pitch_override
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return 0.0
	var forward := -camera.global_basis.z.normalized()
	return asin(clampf(-forward.y, -1.0, 1.0))


## Y scale that undoes the squash of a Y-billboard seen from [param pitch].
func get_height_scale(pitch: float) -> float:
	var full := 1.0 / maxf(cos(pitch), 0.2)
	return lerpf(1.0, full, foreshortening_compensation)


func get_animation_name() -> StringName:
	var view := facing.get_view_name(get_camera_yaw()) if facing != null else &"down"
	return StringName("%s_%s" % [state, view])


func set_state(new_state: StringName) -> void:
	state = new_state


func _process(_delta: float) -> void:
	refresh()


## Plays the right animation on every layer, keeping them in sync.
func refresh() -> void:
	scale.y = get_height_scale(get_camera_pitch())
	var animation := get_animation_name()
	for layer in get_layers():
		var has_animation := layer.sprite_frames != null and layer.sprite_frames.has_animation(animation)
		layer.visible = has_animation
		if not has_animation:
			continue
		if layer.animation != animation:
			var frame := layer.frame
			var progress := layer.frame_progress
			layer.play(animation)
			layer.set_frame_and_progress(frame % layer.sprite_frames.get_frame_count(animation), progress)
		elif not layer.is_playing():
			layer.play(animation)
