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

enum ShadowMode {
	## Real shadows cast by the sprite's opaque pixels; the drawn blob is hidden.
	CAST,
	## Only the drawn blob shadow under the feet; sprites cast nothing.
	BLOB,
	## Both.
	BOTH,
}

@export var facing: FacingComponent
## How this character shows its shadow. See [method apply_shadow_mode].
@export var shadow_mode: ShadowMode = ShadowMode.CAST:
	set(value):
		shadow_mode = value
		if is_inside_tree():
			apply_shadow_mode()
## Name of the layer holding the drawn blob shadow.
@export var shadow_layer_name: StringName = &"Shadow"

const CASTER_NAME := "ShadowCaster"
@export_range(0.0, 1.0) var foreshortening_compensation: float = 1.0
## Overrides the camera yaw; otherwise the viewport's active camera is used.
var camera_yaw_override: Variant = null
## Overrides the camera pitch (radians looking down); otherwise the active camera's.
var camera_pitch_override: Variant = null

var state: StringName = &"idle"
## Playback speed for every layer (heavy wind-ups play slower).
var speed: float = 1.0

var _restart: bool = false
var _flash_left: float = 0.0


func _ready() -> void:
	apply_shadow_mode()


## Visible layers are always plain transparent sprites, drawn back to front
## by render_priority, and never cast. Shadows come from a hidden twin under
## each layer (CASTER_NAME): same frames, discard alpha cut, shadows only.
## The twin never draws in the colour pass, so it can't hide or z-fight the
## visible layers. (An earlier version cast from the visible layers with the
## opaque pre-pass cut: coplanar layers then hid each other, e.g. the sword
## in the hand facing right.)
func apply_shadow_mode() -> void:
	var cast := shadow_mode != ShadowMode.BLOB
	for layer in get_layers():
		layer.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var caster := get_caster(layer)
		if cast and not is_shadow_layer(layer):
			if caster == null:
				caster = _make_caster(layer)
		elif caster != null:
			caster.free()
	refresh()


## The shadow-only twin of [param layer], or null.
func get_caster(layer: AnimatedSprite3D) -> AnimatedSprite3D:
	return layer.get_node_or_null(NodePath(CASTER_NAME)) as AnimatedSprite3D


func _make_caster(layer: AnimatedSprite3D) -> AnimatedSprite3D:
	var caster := AnimatedSprite3D.new()
	caster.name = CASTER_NAME
	caster.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	caster.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	layer.add_child(caster)
	_sync_caster(layer, caster)
	return caster


## Copies the layer's look and current frame onto its caster. The caster is
## a child of the layer, so it inherits position, scale and visibility.
func _sync_caster(layer: AnimatedSprite3D, caster: AnimatedSprite3D) -> void:
	caster.billboard = layer.billboard
	caster.texture_filter = layer.texture_filter
	caster.pixel_size = layer.pixel_size
	caster.offset = layer.offset
	if caster.sprite_frames != layer.sprite_frames:
		caster.sprite_frames = layer.sprite_frames
	if layer.sprite_frames == null or not layer.sprite_frames.has_animation(layer.animation):
		return
	if caster.animation != layer.animation:
		caster.animation = layer.animation
	caster.frame = layer.frame


func is_shadow_layer(layer: AnimatedSprite3D) -> bool:
	return layer.name == shadow_layer_name


func shows_blob() -> bool:
	return shadow_mode != ShadowMode.CAST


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


## Changing state starts the new animation from its first frame; a view
## change (camera turn) keeps the frame so walk cycles do not hitch.
func set_state(new_state: StringName, new_speed: float = 1.0) -> void:
	if new_state != state:
		_restart = true
	state = new_state
	speed = new_speed


## True when any layer has art for [param query_state] (e.g. unarmed has no
## "attack"), so callers can fall back to another state.
func has_state(query_state: StringName) -> bool:
	var probe := StringName("%s_down" % query_state)
	for layer in get_layers():
		if layer.sprite_frames != null and layer.sprite_frames.has_animation(probe):
			return true
	return false


## Tints every layer [param color] for [param duration] seconds (hit flash
## for art without a hurt animation).
func flash(color: Color, duration: float) -> void:
	_flash_left = duration
	for layer in get_layers():
		layer.modulate = color


func stop_flash() -> void:
	_flash_left = 0.0
	for layer in get_layers():
		layer.modulate = Color.WHITE


func is_flashing() -> bool:
	return _flash_left > 0.0


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			stop_flash()
	refresh()


## Plays the right animation on every layer, keeping them in sync.
func refresh() -> void:
	scale.y = get_height_scale(get_camera_pitch())
	var animation := get_animation_name()
	var restart := _restart
	_restart = false
	for layer in get_layers():
		var has_animation := layer.sprite_frames != null and layer.sprite_frames.has_animation(animation)
		layer.visible = has_animation and (shows_blob() or not is_shadow_layer(layer))
		if not has_animation:
			continue
		layer.speed_scale = speed
		if restart:
			layer.play(animation)
			layer.set_frame_and_progress(0, 0.0)
		elif layer.animation != animation:
			var frame := layer.frame
			var progress := layer.frame_progress
			layer.play(animation)
			layer.set_frame_and_progress(frame % layer.sprite_frames.get_frame_count(animation), progress)
		elif not layer.is_playing() and layer.sprite_frames.get_animation_loop(animation):
			layer.play(animation)
		var caster := get_caster(layer)
		if caster != null:
			_sync_caster(layer, caster)
