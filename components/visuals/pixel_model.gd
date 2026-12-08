class_name PixelModel
extends Node3D
## Draws a rigged 3D character model as live pixel art.
##
## The model is rendered into a small SubViewport (one texel per
## [member pixel_size] metres) through an orthographic camera that copies the
## game camera's angle, then shown on a camera-facing quad at the character
## with nearest filtering and a 1-texel outline. So the character keeps the
## pixel look of the sprites while it turns freely, poses and (later) plays
## Mixamo animations, with no baked sprite sheets.
##
## Structure built in _ready:
##   PixelModel
##     Capture (SubViewport, own World3D)   private world, no other objects
##       Pivot > Fall > <model>            toon-shaded copy that gets drawn
##       Camera                            orthographic, copies game camera
##     ShadowPivot > Fall > <model>         copy in the game world, shadows only
##     Display (MeshInstance3D quad)        shows Capture's texture
##
## The capture world is private so captures never pick up other characters.
## The shadow copy gives the real sun a 3D body to cast from.
## Both copies turn to [member facing]'s aim vector at [member turn_speed].
##
## A RagdollComponent takes the body over with [method begin_ragdoll]: the
## shadow copy, in the game world, is what physics moves; its bones are
## mirrored onto the drawn copy and the capture follows the body.
##
## The model is expected in glTF orientation (front = +Z). Takes the
## visual calls a Creature makes (set_state, has_state). With no
## animation for a state it holds the rest
## (T) pose; "death" is a ragdoll, or a procedural fall with no RagdollComponent.
## With a [member locomotion] library, "idle" and "walk" play a blend of
## idle and directional jog clips steered by [member move_velocity].

## Sent after the model copies are (re)built, so attachments such as held
## weapons can be added again.
signal models_rebuilt

## How the model is drawn. The game draws everything in 3D (OFF); pixel
## art stays so it can be switched back on.
enum PixelMode {
	## Pixel art: the capture on the display quad.
	FULL,
	## No pixel art (the default): the model is drawn straight into the 3D
	## scene (the shadow copy becomes the drawn copy) and the capture is
	## switched off.
	OFF,
}

@export var facing: FacingComponent
## The character model (a rigged .glb scene). Swapping it rebuilds both copies.
@export var model_scene: PackedScene:
	set(value):
		model_scene = value
		if is_node_ready():
			_rebuild_models()
## Pixel art or not (see PixelMode). Changing it rebuilds both copies.
@export var pixel_mode: PixelMode = PixelMode.OFF:
	set(value):
		if value == pixel_mode:
			return
		pixel_mode = value
		if is_node_ready():
			_apply_pixel_mode()
			_rebuild_models()
## World size of one pixel in metres (0.06 matches the sprites).
@export var pixel_size: float = 0.06:
	set(value):
		pixel_size = maxf(value, 0.005)
		if is_node_ready():
			_resize_capture()
## Size of the captured box in metres (width, height). It must hold the
## model at any turn, plus the outline.
@export var capture_size: Vector2 = Vector2(2.4, 2.4):
	set(value):
		capture_size = value
		if is_node_ready():
			_resize_capture()
## Height of the capture box centre above the creature's feet.
@export var capture_center_height: float = 0.8
## How fast the model turns towards the aim, radians per second (0 = snap).
@export var turn_speed: float = 18.0
@export var outline_enabled: bool = true
@export var outline_color: Color = Color(0.06, 0.02, 0.1)
@export_range(2, 6) var toon_bands: int = 3
@export_range(0.0, 1.0) var shadow_brightness: float = 0.55
@export var shadow_tint: Color = Color(0.62, 0.55, 0.95)
## Glossy highlight band on materials with low roughness (the void skin).
@export_range(0.0, 1.0) var specular_strength: float = 0.18
## Multiplies every glowing (emissive) surface, e.g. the eyes.
@export_range(0.0, 8.0, 0.1) var emission_strength: float = 1.0:
	set(value):
		emission_strength = value
		for i in _materials.size():
			_materials[i].set_shader_parameter(&"emission", _base_emission[i] * value)
## Pulls glowing surfaces this far (metres) towards the camera so recessed
## eyes still show from the game's high camera angle. It also shows them
## through the head from the side, so the voids, whose eyes stand out of
## the face, set 0 (void_creature.tscn).
@export var emission_depth_bias: float = 0.04
## Glow that bleeds from bright pixels (the eyes) onto their neighbours in
## the pixel image (0 = none, 1 = strong).
@export_range(0.0, 1.0) var glow_halo: float = 0.0:
	set(value):
		glow_halo = value
		if _display_material != null:
			_display_material.set_shader_parameter(&"glow_halo", value)
## Smooth full-resolution glow drawn over each glowing spot (the eyes),
## outside the pixel capture. 0 = off.
@export_range(0.0, 3.0, 0.05) var soft_glow: float = 0.0:
	set(value):
		soft_glow = value
		if is_node_ready():
			_rebuild_glows()
## Colour of the soft glow. Transparent (the default) takes it from the
## glowing material (the eyes' own colour). Only the hue counts.
@export var glow_color: Color = Color(0, 0, 0, 0):
	set(value):
		glow_color = value
		if _glow_material != null:
			_glow_material.set_shader_parameter(
				&"glow_color", _full_hue(glow_color if glow_color.a > 0.0 else _spot_color)
			)
## Radius of each soft glow in metres.
@export var soft_glow_radius: float = 0.08:
	set(value):
		soft_glow_radius = value
		if _glow_material != null:
			_glow_material.set_shader_parameter(&"radius", value)
## Glowing pixels (the eyes) are multiplied by this so they go past white
## and the scene's glow (WorldEnvironment glow) blooms them. 1 = no bloom.
@export_range(1.0, 8.0, 0.1) var bloom_boost: float = 1.0:
	set(value):
		bloom_boost = value
		_update_bloom()
## Cast a real shadow from the model.
@export var cast_shadow: bool = true
## Light direction used when the scene has no DirectionalLight3D.
@export var fallback_light_direction: Vector3 = Vector3(-0.35, -0.7, -0.6)
## Share of the scene's ambient light added to the sun or moon in the
## picture's tint (see _light_tint).
const AMBIENT_TINT := 0.35
## The picture never gets darker than this, so characters stay readable at
## night.
const MIN_TINT := 0.22
## Seconds the procedural death fall takes.
@export var death_fall_time: float = 0.35

@export_group("Void skin")
## Surfaces whose imported material has this name (&"void_skin") get the
## void skin (void_skin.gdshader) instead of toon shading. Empty = none.
@export var void_surface: StringName = &"":
	set(value):
		if value == void_surface:
			return
		void_surface = value
		if is_node_ready():
			_update_display_outline()
			_rebuild_models()
## Colour of the rim glow on the void skin's silhouette.
@export var void_rim_color: Color = Color("8a3cff"):
	set(value):
		void_rim_color = value
		_update_void_params()
## 0 (the default) leaves the skin pure black.
@export_range(0.0, 4.0, 0.05) var void_rim_strength: float = 0.0:
	set(value):
		void_rim_strength = value
		_update_void_params()
## How far in from the silhouette the rim reaches (0..1).
@export_range(0.01, 1.0, 0.01) var void_rim_width: float = 0.5:
	set(value):
		void_rim_width = value
		_update_void_params()

@export_group("Locomotion")
## Idle and jog clips blended by how the character moves relative to where it
## faces. Keys: idle, jog_forward, jog_backward, jog_left, jog_right (any
## missing jog falls back to the others). Optional whole-body set for a
## weapon in hand (see set_armed_idle): armed_idle (at ease), combat_idle
## (in a fight, see notify_combat) and armed_jog_forward/backward/left/right. The clips target Godot's humanoid
## skeleton (%GeneralSkeleton with standard bone names), so they play on any
## humanoid model imported with the shared humanoid bone map.
## Null = the model holds its rest pose.
@export var locomotion: AnimationLibrary:
	set(value):
		locomotion = value
		_locomotion_clips = _make_in_place(value)
		if is_node_ready():
			_rebuild_locomotion()
## One-off clips played over the locomotion with [method play_action]:
## draw and sheathe, attacks, hit reactions. Same skeleton as the
## locomotion. Each also gets a reversed copy, "<name>_reversed".
## They only move the upper body (spine, arms, head) so the legs keep
## jogging underneath.
@export var actions: AnimationLibrary:
	set(value):
		actions = value
		_action_clips = _with_reversed(value)
		if is_node_ready():
			_rebuild_locomotion()
## Seconds the upper body takes to blend into and out of the armed idle.
@export var armed_blend_time: float = 0.2
## Seconds after the last combat event (notify_combat) that an armed body
## keeps its combat stance before it eases back to the armed idle at ease.
@export var combat_stance_time: float = 5.0
## Seconds the stance takes to settle in or out.
@export var combat_stance_blend_time: float = 0.6
## How much the armed idle holds the weapon arm's shoulder and upper arm
## (0 = they swing with the jog, 1 = held still). Forearm and hand are held.
@export_range(0.0, 1.0) var armed_upper_arm_weight: float = 0.5
## How much an action moves the spine; the rest stays the locomotion's, so
## the jog's bob and sway live on under attacks. Arms and head follow it fully.
@export_range(0.0, 1.0) var action_spine_weight: float = 0.6
## How much of an action's own chest turn (wind-up, follow-through) the chest
## makes. The clips turn with their hips and feet, which here stay put, so
## all of it would wring the waist.
@export_range(0.0, 1.0) var action_twist: float = 0.6
## Most the chest turns off the aim during an action.
@export_range(0.0, 90.0) var action_twist_limit_degrees: float = 50.0
## Seconds a hand takes to close into a fist or open again (see set_fist).
@export var fist_time: float = 0.08
## How curled an open hand is standing (0 = fingers straight, 1 = fist), and
## jogging (blends in with the jog).
@export_range(0.0, 1.0) var hand_relaxed: float = 0.35
@export_range(0.0, 1.0) var hand_relaxed_jog: float = 0.55
## Ground speed (m/s) the jog clips show at normal playback. Faster or
## slower movement speeds the clips up or down so the feet don't slide.
@export var locomotion_speed: float = 2.4
## How many times farther the armed jog clips (armed_jog_*) carry the body
## per second than the bare jogs at the same playback: the armed run takes
## longer strides, so it plays slower for the same ground speed. Measured
## from the stance foot's travel in the two forward jogs.
@export var armed_stride_scale: float = 1.6
## Degrees the spine tips forward running with the armed set, at full
## forward speed (less on a strafe, none running backwards).
@export_range(0.0, 30.0) var armed_run_lean_degrees: float = 11.0
## How quickly the blend follows a change of direction (higher = snappier).
@export var locomotion_smoothing: float = 10.0
## Turning on the spot steps the feet: the locomotion blends this far
## (0..1) towards the sideways jog on the side of the turn, so the feet
## shuffle round instead of the body spinning on planted feet. 0 = off.
@export_range(0.0, 1.0) var shuffle_amount: float = 0.45
## Turn speed (rad/s) below which standing turns don't shuffle, and the one
## at which the shuffle is full.
@export var shuffle_min_turn: float = 0.8
@export var shuffle_full_turn: float = 5.0
## Playback speed of the shuffle steps.
@export var shuffle_time_scale: float = 0.9
## Seconds a shuffle carries on after the turn stops, so a quick flick of
## the aim still gets a step or two.
@export var shuffle_hold: float = 0.25

@export_group("Full-body actions")
## How much an action moves the hips, legs and whole spine while the body
## stands (0 = upper body only). The attack, block and draw clips are
## full-body moves (lunges, crouched guards, stepping into a swing); on
## straight, idle legs their arms end up flung out in the air. Moving, the
## legs keep the locomotion whatever this is.
@export_range(0.0, 1.0) var action_body_weight: float = 1.0
## Seconds the legs take to step into an action's stance, and back out.
@export var action_body_fade_in: float = 0.16
@export var action_body_fade_out: float = 0.32
## Locomotion blend (0 standing .. 1 full jog) at which an action stops
## moving the legs: between 0 and this the legs share.
@export_range(0.05, 1.0) var action_body_moving: float = 0.5
## Actions that never move the legs (the stagger falls to the ground).
@export var upper_body_actions: Array[StringName] = [&"hit_knockback"]

@export_group("Root motion")
## Action clips that carry a [constant ROOT_MOTION_TRACK] track (baked by
## tools/godot/bake_root_motion.gd from the hips or a mocap root bone) move
## the body through RootMotionComponent instead of sliding the hips away from
## the collider. Off = the track is ignored and the body stays put.
@export var root_motion_enabled: bool = true

@export_group("Body motion")
## Seconds per breath at rest and right after exertion, and how far a breath
## lifts the chest (degrees).
@export var breath_period: float = 3.6
@export var breath_period_exerted: float = 1.5
@export_range(0.0, 6.0) var breath_degrees: float = 1.8
@export_range(0.0, 6.0) var breath_degrees_exerted: float = 3.2
## Seconds exertion (moving, swinging) takes to wear off.
@export var exertion_recovery: float = 4.0
## Slow side-to-side sway of the spine at rest: degrees and seconds.
@export_range(0.0, 5.0) var sway_degrees: float = 0.9
@export var sway_period: float = 6.5
## The spine leans into a change of velocity (forward setting off, back
## on stopping, into turns): this many degrees per m/s of difference
## between the velocity and a copy of it that trails by lean_lag_time
## seconds, at most max_lean_degrees. It follows a spring that overshoots a
## little, so stops settle.
@export var lean_degrees_per_speed: float = 2.4
@export var lean_lag_time: float = 0.35
@export var max_lean_degrees: float = 9.0
@export var lean_stiffness: float = 110.0
@export var lean_damping: float = 13.0
## The head leads a turn by this many seconds of the turn speed, at most
## head_turn_degrees.
@export var head_turn_lead: float = 0.1
@export var head_turn_degrees: float = 25.0

var state: StringName = &"idle"
var speed: float = 1.0
## Yaw the model shows now (FacingComponent convention: turns -Z onto the aim).
var yaw: float = 0.0
## Camera the capture copies. Null = the viewport's active camera.
var camera_override: Camera3D
## World velocity of the character, set by its owner each frame. Drives the
## locomotion blend while [member state] is "walk".
var move_velocity: Vector3 = Vector3.ZERO
## Where the locomotion blend is now: x = right, y = forward (see
## get_locomotion_target).
var locomotion_blend: Vector2 = Vector2.ZERO
## Standing turn speed now (rad/s, + = turning left), eased; drives the shuffle.
var turn_rate: float = 0.0
## How much the current action moves the legs and hips now (0..1, eased).
var body_blend: float = 0.0
## Procedural lean of the spine now (x = pitch, y = roll, radians) and how
## out of breath the body is (0..1).
var body_lean: Vector2 = Vector2.ZERO
var exertion: float = 0.0
## Local playback speed of this model alone (1 = normal). CombatHitStop drops
## it for a few hundredths of a second when this body lands or takes a blow;
## every animation, turn and fade this model runs is slowed by it, nothing
## else in the scene is.
var local_time_scale: float = 1.0

var _capture: SubViewport
var _capture_camera: Camera3D
var _capture_pivot: Node3D
var _shadow_pivot: Node3D
var _display: MeshInstance3D
var _display_material: ShaderMaterial
var _materials: Array[ShaderMaterial] = []
## Fresnel rim strength inside a capture, relative to void_rim_strength.
const CAPTURE_RIM_SCALE := 0.5
## Brightest the rim may get (below the bloom threshold, so only the eyes
## bloom): in a capture under the display's glow threshold, in the scene
## under the WorldEnvironment glow's HDR threshold.
const CAPTURE_RIM_CAP := 0.8
const SCENE_RIM_CAP := 0.95
## How much darker than the rim colour a void's pixel outline is.
const VOID_OUTLINE_DARKEN := 0.45
## Drawn in 3D, the soft eye glow is gone with the head this side on to the
## camera (dot of the head's forward and the way to the camera) and full
## from GLOW_FULL on.
const GLOW_SIDE_ON := 0.05
const GLOW_FULL := 0.5
## Metres the 3D eye glow is pulled towards the camera: past the brow and
## nose, so they don't cut holes in the halo, while the back of the head
## (much further) still hides it.
const GLOW_PULL := 0.06
## The void skin materials among _materials.
var _void_materials: Array[ShaderMaterial] = []
var _base_emission: Array[Color] = []
## Per toon material: the imported material's name, colour and glow.
var _material_sources: Array[StringName] = []
var _imported_albedo: Array[Color] = []
var _imported_emission: Array[Color] = []
var _animation_players: Array[AnimationPlayer] = []
var _locomotion_clips: AnimationLibrary
var _locomotion_trees: Array[AnimationTree] = []
## Path, relative to each model copy, of the Node3D the root motion track
## animates. Every copy gets one so the track always resolves.
const ROOT_MOTION_TRACK := ^"RootMotion"
## Extracts the action's root motion (AnimationTree.get_root_motion_position)
## on the game-world copy. Its library holds the action clips stripped down to
## the root motion track, so it never poses a bone.
var _root_tree: AnimationTree
var _root_skeleton: Skeleton3D
## The current action has root motion (and the root tree is playing it).
var _root_clip_active: bool = false
var _root_clip_length: float = 0.0
## World-space root motion gathered since the last take_root_motion().
var _root_motion: Vector3 = Vector3.ZERO
static var _root_library_cache := {}
var _action_clips: AnimationLibrary
var _action_serial: int = 0
var _action_speed: float = 1.0
var _action_time: float = 0.0
## Which of the two action one-shots plays the current action (1 is on top).
var _action_slot: int = 0
## Locomotion clips whose two steps are made mirror images (symmetrize_gait).
## The strafes have no mirror image in themselves (it is the other strafe).
const SYMMETRIC_GAITS: Array[StringName] = [
	&"jog_forward", &"jog_backward", &"armed_jog_forward", &"armed_jog_backward"
]
## The bare jogs (no weapon in hand, or one sheathed): their chest rocks
## side to side with the hips' roll on every step, about 9 degrees, which
## swings the head across a few pixels twice a second. steady_torso takes
## most of that rocking out.
const STEADY_TORSO_GAITS: Array[StringName] = [
	&"jog_forward", &"jog_backward", &"jog_left", &"jog_right"
]
## How much of the bare jogs' side-to-side chest rock steady_torso removes
## (0 = the clip's own, 1 = the chest held at its average lean).
const TORSO_STEADINESS := 0.8
## The tree's fade runs a couple of frames behind play_action.
const COVER_MARGIN := 0.05
## Seconds until the one-shot under the current one can stop (it is covered).
var _cover_left: float = 0.0
var _action_clip: StringName = &""
var _armed_clip: StringName = &""
var _armed_blend: float = 0.0
## The armed idle is the whole-body armed locomotion set (set_armed_idle).
var _armed_full_body: bool = false
var _armed_idle_full_body: bool = false
## 0..1: how much the armed locomotion set plays over the bare one.
var _armed_body_blend: float = 0.0
## Seconds of combat stance left (notify_combat), and its blend 0..1.
var _combat_left: float = 0.0
var combat_stance: float = 0.0
var _fist_target := {&"Left": 0.0, &"Right": 0.0}
## ShieldVisualComponent holds a shield in the left hand now, so nothing
## else should open it.
var has_shield_in_hand: bool = false
## The off-hand weapon visual has drawn a weapon into the left hand.
var has_off_hand_weapon_in_hand: bool = false
var _shield_backpedal_blend: float = 0.0
var _dual_backpedal_blend: float = 0.0
## Side -> the fist is round a handle (see FistModifier.gripping).
var _fist_grip: Dictionary = {&"Left": false, &"Right": false}
var _fist := {&"Left": 0.0, &"Right": 0.0}
var _fist_modifiers: Array[FistModifier] = []
var _torso_modifiers: Array[TorsoAimModifier] = []
var _body_modifiers: Array[BodyMotionModifier] = []
var _recoil_modifiers: Array[HitRecoilModifier] = []
## The current action may move the legs (see upper_body_actions).
var _action_full_body: bool = true
## The current action's own action_body_weight (-1 = none, see
## set_action_body_weight).
var _action_body_override: float = -1.0
## The action is playing and not fading out.
var _action_playing: bool = false
var _lean_velocity: Vector2 = Vector2.ZERO
var _trailing_velocity: Vector3 = Vector3.ZERO
var _breath_phase: float = 0.0
var _sway_phase: float = 0.0
var _head_yaw: float = 0.0
## Shared ease-in-out for the action fades.
static var _ease_curve: Curve
## Animation whose chest turn the torso follows, with its fades. Kept while
## it fades out.
var _aim_clip: Animation
var _aim_fade_in: float = 0.0
var _aim_fade_out: float = 0.0
## Weight of the action layer, as the one-shot fades it.
var _action_blend: float = 0.0
## Chest and head yaw the torso is turned to (x, y) and what it came from:
## a new action's yaws fade in over the last one's.
var _aim_yaws: Vector2 = Vector2.ZERO
var _aim_from: Vector2 = Vector2.ZERO
var _aim_mix: float = 1.0
static var _reversed_cache := {}
var _glow_material: ShaderMaterial
var _glows: Array[Node3D] = []
var _glow_anchors: Array[Node3D] = []
## Colour of the glowing material the soft glows were placed on.
var _spot_color: Color = Color.WHITE
## The world's DirectionalLight3Ds (sun and moon); the brightest one lights
## the model.
var _lights: Array[DirectionalLight3D] = []
var _world_env: WorldEnvironment
var _death: float = 0.0
## Draws a lying body this far (metres) in front of the grass it lies in.
const RAGDOLL_GRASS_PULL := 0.35
var _ragdolling: bool = false
## Bone the capture follows while ragdolling (-1 = set_ragdoll_motion's point).
var _ragdoll_root: int = -1
## Shadow skeleton's bone poses with the physics applied, as last seen.
var _ragdoll_poses: Array[Transform3D] = []
var _ragdoll_focus: Vector3 = Vector3.ZERO
## World motion of a body tumbling in one piece.
var _ragdoll_motion: Transform3D = Transform3D.IDENTITY


func _ready() -> void:
	_build()
	if facing != null:
		yaw = FacingComponent.yaw_of(facing.aim_vector)
	_apply_pose()


func _process(delta: float) -> void:
	# Hit-stop and other local slow-downs: everything below runs on this
	# body's own clock.
	delta *= local_time_scale
	update_turn(delta)
	_update_death(delta)
	_update_locomotion(delta)
	_update_body_motion(delta)
	for recoil_modifier in _recoil_modifiers:
		recoil_modifier.advance(delta)
	_update_fists(delta)
	_apply_pose()
	_sync_light()
	_sync_capture()
	_update_glow()


# --- Creature visual API ----------------------------------------------------


## Plays the model's animation named [param new_state] when it has one.
func set_state(new_state: StringName, new_speed: float = 1.0) -> void:
	var changed := new_state != state
	state = new_state
	speed = new_speed
	if changed and new_state != &"death":
		_death = 0.0
	for player in _animation_players:
		player.speed_scale = new_speed
		if player.has_animation(new_state) and (changed or not player.is_playing()):
			player.play(new_state)


## True when the model has an animation for [param query_state]. "death"
## always exists (procedural fall).
func has_state(query_state: StringName) -> bool:
	if query_state == &"death":
		return true
	if not _locomotion_trees.is_empty() and query_state in [&"idle", &"walk"]:
		return true
	for player in _animation_players:
		if player.has_animation(query_state):
			return true
	return false


func refresh() -> void:
	_apply_pose()
	_sync_capture()


# --- Turning ----------------------------------------------------------------


## Turns [member yaw] towards the facing aim, at most turn_speed * delta.
func update_turn(delta: float) -> void:
	if facing == null or state == &"death" or _ragdolling:
		return
	var target := FacingComponent.yaw_of(facing.aim_vector)
	var before := yaw
	if turn_speed <= 0.0:
		yaw = target
	else:
		yaw = rotate_toward(yaw, target, turn_speed * delta)
	if delta > 0.0:
		var cap := maxf(shuffle_full_turn, 0.001)
		var rate := clampf(angle_difference(before, yaw) / delta, -cap, cap)
		# Rises at once, falls from full to nothing over shuffle_hold, so a
		# flick of the aim still gets a step or two.
		if absf(rate) >= absf(turn_rate):
			turn_rate = rate
		else:
			turn_rate = move_toward(turn_rate, rate, cap / maxf(shuffle_hold, 0.001) * delta)


## Forward direction the model faces now, on the ground plane.
func get_forward() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, yaw)


## Jolts the body with a blow traveling along [param world_push] (world
## space, the attacker towards this body) that lands at [param height],
## [param strength] 0..1 (see HitRecoilModifier). Nothing once dead.
func recoil(world_push: Vector3, height: HitData.Height, strength: float) -> void:
	if state == &"death" or _ragdolling:
		return
	var forward := get_forward()
	var left := Vector3.UP.cross(forward)
	# Model space: front +Z, the body's left +X.
	var local := Vector3(world_push.dot(left), 0.0, world_push.dot(forward))
	for recoil_modifier in _recoil_modifiers:
		recoil_modifier.kick(local, height, strength)


## The recoil modifiers (one per copy of the model).
func get_recoil_modifiers() -> Array[HitRecoilModifier]:
	return _recoil_modifiers


# --- Capture ----------------------------------------------------------------


## Capture resolution in pixels.
func get_capture_pixels() -> Vector2i:
	return Vector2i(
		ceili(capture_size.x / pixel_size - 0.001), ceili(capture_size.y / pixel_size - 0.001)
	)


## Offset that moves [param point] onto the pixel grid of a camera with
## [param basis], so the image only moves in whole pixels (no shimmer).
static func pixel_snap_offset(point: Vector3, basis: Basis, size: float) -> Vector3:
	var right := basis.x.normalized()
	var up := basis.y.normalized()
	var x := point.dot(right)
	var y := point.dot(up)
	return right * (roundf(x / size) * size - x) + up * (roundf(y / size) * size - y)


func get_display() -> MeshInstance3D:
	return _display


func get_capture_viewport() -> SubViewport:
	return _capture


## The toon materials put on the captured model, one per surface.
func get_toon_materials() -> Array[ShaderMaterial]:
	return _materials


func _get_camera() -> Camera3D:
	if camera_override != null:
		return camera_override
	return get_viewport().get_camera_3d() if is_inside_tree() else null


func _sync_capture() -> void:
	if _capture == null or not is_inside_tree():
		return
	var camera := _get_camera()
	var basis := (
		camera.global_basis.orthonormalized()
		if camera != null
		else Basis(Vector3.RIGHT, -deg_to_rad(35.0))
	)
	var center := (
		_ragdoll_focus if _ragdolling else global_position + Vector3.UP * capture_center_height
	)
	var snap := pixel_snap_offset(center, basis, pixel_size)
	# Private world: the creature's feet are its origin.
	_capture_camera.global_transform = Transform3D(
		basis, center - global_position + snap + basis.z * 20.0
	)
	_display.global_transform = Transform3D(basis, center + snap)
	# Centred on a lying body, half the picture is under the ground.
	_display_material.set_shader_parameter(&"above_ground", _ragdolling)
	_display_material.set_shader_parameter(
		&"depth_pull", RAGDOLL_GRASS_PULL if _ragdolling else 0.0
	)
	_display_material.set_shader_parameter(
		&"ground_height", minf(global_position.y, center.y - 0.1) + 0.03
	)


func _resize_capture() -> void:
	if _capture == null:
		return
	var pixels := get_capture_pixels()
	_capture.size = pixels
	_capture_camera.size = pixels.y * pixel_size
	var quad := _display.mesh as QuadMesh
	quad.size = Vector2(pixels) * pixel_size


func _sync_light() -> void:
	if _lights.is_empty() or _lights.any(func(l: DirectionalLight3D) -> bool: return not is_instance_valid(l)):
		_find_lights()
	var sun := _brightest_light()
	var direction := -sun.global_basis.z if sun != null else fallback_light_direction
	_set_shader_param(&"light_direction", direction.normalized())
	if _display_material != null:
		_display_material.set_shader_parameter(&"light_tint", _light_tint(sun))


## The lit (visible, non-zero energy) light with the most energy: the sun by
## day, the moon by night. The first light if none is lit.
func _brightest_light() -> DirectionalLight3D:
	var best: DirectionalLight3D = null
	for light in _lights:
		if not is_instance_valid(light) or not light.visible:
			continue
		if best == null or light.light_energy > best.light_energy:
			best = light
	return best


## How much light reaches the model's picture: white under a full sun, warm
## and dim at dusk, cool and dark under the moon. The picture is unshaded, so
## without this a character would glow at night.
func _light_tint(light: DirectionalLight3D) -> Color:
	if light == null:
		return Color.WHITE
	var key := light.light_color * clampf(light.light_energy, 0.0, 1.0)
	var ambient := Color(0.35, 0.35, 0.35)
	if is_instance_valid(_world_env) and _world_env.environment != null:
		var env := _world_env.environment
		ambient = env.ambient_light_color * env.ambient_light_energy
	var tint := key + ambient * AMBIENT_TINT
	return Color(
		clampf(tint.r, MIN_TINT, 1.0), clampf(tint.g, MIN_TINT, 1.0), clampf(tint.b, MIN_TINT, 1.0))


func _find_lights() -> void:
	_lights.clear()
	_world_env = null
	if not is_inside_tree():
		return
	var root := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	for light: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", true, false):
		# Only this model's own world: not the capture's, nor the private
		# worlds of icon renders and UI previews.
		if not _capture.is_ancestor_of(light) and light.get_world_3d() == get_world_3d():
			_lights.append(light)
	for env: WorldEnvironment in root.find_children("*", "WorldEnvironment", true, false):
		if not _capture.is_ancestor_of(env) and env.is_inside_tree() and env.get_viewport().find_world_3d() == get_world_3d():
			_world_env = env
			break


# --- Pose -------------------------------------------------------------------


func _update_death(delta: float) -> void:
	if state == &"death" and not _has_animation(&"death"):
		_death = minf(_death + delta / maxf(death_fall_time, 0.01), 1.0)
	else:
		_death = 0.0


## Progress of the procedural death fall, 0 (standing) to 1 (lying).
func get_death_progress() -> float:
	return _death


func _apply_pose() -> void:
	for pivot in [_capture_pivot, _shadow_pivot]:
		if pivot == null:
			continue
		# +PI: the glTF model faces +Z, yaw turns -Z onto the aim.
		pivot.rotation = Vector3(0.0, yaw + PI, 0.0)
		var fall := pivot.get_child(0) as Node3D
		if _ragdolling:
			# The same motion in each copy's own frame (the shadow pivot's
			# world is the game's, the capture pivot's is the creature's).
			var upright: Transform3D = global_transform * pivot.transform
			fall.transform = upright.affine_inverse() * _ragdoll_motion * upright
			continue
		var t := ease(_death, 0.5)
		# Tip over backwards and slide so the body lies centred on the spot.
		fall.rotation = Vector3(-PI / 2.0 * t, 0.0, 0.0)
		fall.position = Vector3(0.0, 0.08 * t, -0.7 * t)


# --- Ragdoll ------------------------------------------------------------------


## Skeleton of the shadow copy, the one in the game world that physics can
## move. Null when the model has none.
func get_simulation_skeleton() -> Skeleton3D:
	return _find_skeleton(_shadow_pivot)


## Skeleton of the drawn copy.
func get_capture_skeleton() -> Skeleton3D:
	return _find_skeleton(_capture_pivot)


static func _find_skeleton(pivot: Node3D) -> Skeleton3D:
	if pivot == null:
		return null
	var skeletons := pivot.find_children("*", "Skeleton3D", true, false)
	return skeletons[0] as Skeleton3D if not skeletons.is_empty() else null


## Box round the model's meshes in the model's own space (empty = no meshes).
func get_model_bounds() -> AABB:
	var bounds := AABB()
	if _shadow_pivot == null or _shadow_pivot.get_child(0).get_child_count() == 0:
		return bounds
	var root := _shadow_pivot.get_child(0).get_child(0) as Node3D
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var box := root.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
	return bounds


## Where the model stands in the game world.
func get_model_transform() -> Transform3D:
	return global_transform * _shadow_pivot.transform


func is_ragdolling() -> bool:
	return _ragdolling


## Point the capture is centred on while ragdolling.
func get_ragdoll_focus() -> Vector3:
	return _ragdoll_focus


## Stops the animation and hands the body to physics. The capture follows
## [param root_bone] of the simulation skeleton; -1 = the body moves in one
## piece (see set_ragdoll_motion).
func begin_ragdoll(root_bone: int) -> void:
	_ragdolling = true
	for recoil_modifier in _recoil_modifiers:
		recoil_modifier.reset()
	_ragdoll_root = root_bone
	_ragdoll_motion = Transform3D.IDENTITY
	_ragdoll_focus = global_position + Vector3.UP * capture_center_height
	for tree in _locomotion_trees:
		tree.active = false
	_root_clip_active = false
	_root_motion = Vector3.ZERO
	if _root_tree != null:
		_root_tree.active = false
	for modifier in _torso_modifiers:
		modifier.weight = 0.0
	for player in _animation_players:
		player.pause()
	var skeleton := get_simulation_skeleton()
	if root_bone < 0 or skeleton == null:
		return
	_read_ragdoll(skeleton)
	if not skeleton.skeleton_updated.is_connected(_on_simulation_updated):
		skeleton.skeleton_updated.connect(_on_simulation_updated)


## Moves the whole model by [param motion] (world space, from where it stood)
## and centres the capture on [param focus].
func set_ragdoll_motion(motion: Transform3D, focus: Vector3) -> void:
	_ragdoll_motion = motion
	_ragdoll_focus = focus


## Keeps the pose physics left the bones in, on both copies.
func bake_ragdoll() -> void:
	_write_poses(get_simulation_skeleton())
	_write_poses(get_capture_skeleton())


## Gives the body back to the animation.
func end_ragdoll() -> void:
	if not _ragdolling:
		return
	_ragdolling = false
	_ragdoll_poses.clear()
	_ragdoll_motion = Transform3D.IDENTITY
	var simulated := get_simulation_skeleton()
	if simulated != null and simulated.skeleton_updated.is_connected(_on_simulation_updated):
		simulated.skeleton_updated.disconnect(_on_simulation_updated)
	for skeleton in [simulated, get_capture_skeleton()]:
		if skeleton != null:
			skeleton.reset_bone_poses()
	for tree in _locomotion_trees:
		tree.active = true
	if _root_tree != null:
		_root_tree.active = true
	_apply_pose()
	_sync_capture()


## Physical bones are modifiers: their pose is only on the skeleton while it
## sends skeleton_updated, so this is the place to copy it.
func _on_simulation_updated() -> void:
	var skeleton := get_simulation_skeleton()
	if not _ragdolling or skeleton == null or not skeleton.is_inside_tree():
		return
	_read_ragdoll(skeleton)
	_write_poses(get_capture_skeleton())
	_sync_capture()


func _read_ragdoll(skeleton: Skeleton3D) -> void:
	_ragdoll_poses.resize(skeleton.get_bone_count())
	for bone in skeleton.get_bone_count():
		_ragdoll_poses[bone] = skeleton.get_bone_pose(bone)
	_ragdoll_focus = skeleton.global_transform * skeleton.get_bone_global_pose(_ragdoll_root).origin


func _write_poses(skeleton: Skeleton3D) -> void:
	if skeleton == null or skeleton.get_bone_count() != _ragdoll_poses.size():
		return
	for bone in _ragdoll_poses.size():
		skeleton.set_bone_pose(bone, _ragdoll_poses[bone])


# --- Locomotion -------------------------------------------------------------


## Blend position the locomotion is heading for: the move direction in the
## model's frame (x = right, y = forward), on the diamond the five clips span
## (|x| + |y| = 1). Zero when idle, dead or not moving, except that a
## standing turn leans it towards the sideways jog (see get_shuffle).
func get_locomotion_target() -> Vector2:
	if state != &"walk" or move_velocity.length() < 0.05:
		return Vector2(-signf(turn_rate) * get_shuffle(), 0.0)
	var forward := get_forward()
	var right := forward.cross(Vector3.UP)
	var local := Vector2(move_velocity.dot(right), move_velocity.dot(forward))
	var total := absf(local.x) + absf(local.y)
	return local / total if total > 0.0001 else Vector2.ZERO


## How far a standing turn blends into the shuffle step now (0..shuffle_amount).
func get_shuffle() -> float:
	if state != &"idle" and not (state == &"walk" and move_velocity.length() < 0.05):
		return 0.0
	if _ragdolling or shuffle_full_turn <= shuffle_min_turn:
		return 0.0
	var amount := inverse_lerp(shuffle_min_turn, shuffle_full_turn, absf(turn_rate))
	return clampf(amount, 0.0, 1.0) * shuffle_amount


## Clip playback speed: ground speed over locomotion_speed while walking.
func get_locomotion_time_scale() -> float:
	if get_shuffle() > 0.0:
		return shuffle_time_scale
	if state != &"walk" or locomotion_speed <= 0.0:
		return 1.0
	var ground := Vector2(move_velocity.x, move_velocity.z).length()
	var clip_speed := locomotion_speed * lerpf(1.0, armed_stride_scale, get_armed_body_weight())
	return clampf(ground / clip_speed, 0.5, 2.0)


## How much the whole-body armed locomotion set plays now (0..1).
func get_armed_body_weight() -> float:
	return smoothstep(0.0, 1.0, _armed_body_blend)


## Forward lean (radians) the armed run adds to the spine now.
func get_run_lean() -> float:
	if state != &"walk":
		return 0.0
	var forward := clampf(locomotion_blend.y, 0.0, 1.0)
	return deg_to_rad(armed_run_lean_degrees) * forward * get_armed_body_weight()


## The AnimationTrees playing locomotion (one per model copy).
func get_locomotion_trees() -> Array[AnimationTree]:
	return _locomotion_trees


func _update_locomotion(delta: float) -> void:
	if _locomotion_trees.is_empty():
		return
	var target := get_locomotion_target()
	var weight := 1.0 - exp(-locomotion_smoothing * delta) if locomotion_smoothing > 0.0 else 1.0
	locomotion_blend = locomotion_blend.lerp(target, weight)
	var time_scale := get_locomotion_time_scale()
	if _action_clip != &"" or _action_blend > 0.0:
		_action_time += delta * _action_speed
	_update_torso_aim(delta)
	if _cover_left > 0.0:
		_cover_left -= delta
		if _cover_left <= 0.0:
			_request_action(0, AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
	var armed_target := 1.0 if _armed_clip != &"" else 0.0
	_armed_blend = move_toward(_armed_blend, armed_target, delta / maxf(armed_blend_time, 0.001))
	var full_target := 1.0 if _armed_clip != &"" and _armed_full_body and has_armed_locomotion() else 0.0
	_armed_body_blend = move_toward(
		_armed_body_blend, full_target, delta / maxf(armed_blend_time * 2.0, 0.001)
	)
	_combat_left = maxf(_combat_left - delta, 0.0)
	combat_stance = move_toward(
		combat_stance,
		1.0 if _combat_left > 0.0 else 0.0,
		delta / maxf(combat_stance_blend_time, 0.001)
	)
	var armed_body := smoothstep(0.0, 1.0, _armed_body_blend)
	var off_hand_step := delta / maxf(armed_blend_time, 0.001)
	_shield_backpedal_blend = move_toward(
		_shield_backpedal_blend, 1.0 if has_shield_in_hand else 0.0, off_hand_step
	)
	_dual_backpedal_blend = move_toward(
		_dual_backpedal_blend, 1.0 if has_off_hand_weapon_in_hand else 0.0, off_hand_step
	)
	# Keep the shield close at rest and when backing up. Let more of the arm
	# swing through when jogging forward or to the side.
	var backward := maxf(-locomotion_blend.y, 0.0)
	var jog := clampf(absf(locomotion_blend.x) + maxf(locomotion_blend.y, 0.0), 0.0, 1.0)
	var shield_carry := (0.55 + 0.35 * backward - 0.10 * jog) * armed_body
	var backpedal := 0.9 * backward * armed_body
	# The whole-body set already holds the weapon: the arm layer gives way.
	var armed := smoothstep(0.0, 1.0, _armed_blend) * (1.0 - armed_body)
	_update_body_blend(delta)
	var body := smoothstep(0.0, 1.0, body_blend)
	var idle_pose := armed * (1.0 - clampf(locomotion_blend.length() * 3.0, 0.0, 1.0)) if _armed_idle_full_body else 0.0
	var idle_legs := idle_pose * (1.0 - _action_blend)
	var stance := smoothstep(0.0, 1.0, combat_stance)
	for tree in _locomotion_trees:
		_set_move(tree, "move", armed_body, stance)
		tree.set(&"parameters/speed/scale", time_scale)
		if _locomotion_clips.has_animation(&"shield_backpedal"):
			tree.set(&"parameters/shield_backpedal/blend_amount", shield_carry * _shield_backpedal_blend)
		if _locomotion_clips.has_animation(&"dual_backpedal"):
			tree.set(&"parameters/dual_backpedal/blend_amount", backpedal * _dual_backpedal_blend)
		if _action_clips != null:
			tree.set(&"parameters/armed_idle_pose/blend_amount", idle_pose)
			tree.set(&"parameters/armed/blend_amount", armed)
			tree.set(&"parameters/armed_upper/blend_amount", armed * armed_upper_arm_weight)
			for copy: String in ["spine", "legs"]:
				_set_move(tree, copy + "_move", armed_body, stance)
				tree.set("parameters/%s_speed/scale" % copy, time_scale)
			tree.set(&"parameters/legs/blend_amount", (1.0 - body) * (1.0 - idle_legs))
			tree.set(&"parameters/spine/blend_amount", (1.0 - action_spine_weight) * (1.0 - body) * (1.0 - idle_legs))
	_advance_trees(delta)


## Sets one copy of the move nodes (see _add_move_nodes).
func _set_move(tree: AnimationTree, move: String, armed_body: float, stance: float) -> void:
	tree.set("parameters/%s/blend_position" % move, locomotion_blend)
	if not has_armed_locomotion():
		return
	for space in ["_armed", "_combat"]:
		tree.set("parameters/%s%s/blend_position" % [move, space], locomotion_blend)
	tree.set("parameters/%s_stance/blend_amount" % move, stance)
	tree.set("parameters/%s_mix/blend_amount" % move, armed_body)


## Whether the locomotion has the whole-body armed set (armed_jog_forward).
func has_armed_locomotion() -> bool:
	return _locomotion_clips != null and _locomotion_clips.has_animation(&"armed_jog_forward")


## Something combat happened (a swing, a block, a hit): an armed body takes
## its combat stance for combat_stance_time, then eases back to at ease.
func notify_combat() -> void:
	_combat_left = combat_stance_time


## Runs the AnimationTrees [param delta] seconds of this body's own time (they
## are on manual processing so a hit-stop slows them and no one else), then
## collects the root motion the action moved through.
func _advance_trees(delta: float) -> void:
	for tree in _locomotion_trees:
		if tree.active:
			tree.advance(delta)
	if _root_tree == null or not _root_tree.active:
		return
	_root_tree.advance(delta)
	if not _root_clip_active or _root_skeleton == null:
		return
	if _action_time >= _root_clip_length:
		# Past the clip's last frame: its travel is done.
		_root_clip_active = false
	var local := _root_tree.get_root_motion_position()
	var weight := get_root_motion_weight()
	if weight <= 0.0 or local == Vector3.ZERO:
		return
	# Track values are in the humanoid profile's units (hips height = 1, like
	# every retargeted position track); the skeleton's motion_scale makes them
	# metres, its global basis turns them with the model.
	_root_motion += _root_skeleton.global_basis * (local * _root_skeleton.motion_scale) * weight


## How much of the action's root motion moves the body now: how much the
## action is meant to move the legs (all of it for a full-body action
## standing still, none while jogging or for an upper-body action). Taken at once rather than eased in with the legs: the motion is
## the body's own travel, and following a fading weight would add up to
## travel the clip never makes (the way out of a lunge counted at full
## weight, the way in at half).
func get_root_motion_weight() -> float:
	if not _root_clip_active or not _action_full_body:
		return 0.0
	# Not get_action_body_target(): that lets go of the legs for the clip's
	# fade-out, but the clip's travel runs to its last frame.
	var moving := _get_moving()
	var weight := _action_body_override if _action_body_override >= 0.0 else action_body_weight
	return weight * (1.0 - smoothstep(0.0, 1.0, moving))


## The root motion (world metres) gathered since the last call, and clears it.
## RootMotionComponent turns it into the body's velocity each physics step.
func take_root_motion() -> Vector3:
	var motion := _root_motion
	_root_motion = Vector3.ZERO
	return motion


## Whether the playing action carries root motion.
func has_root_motion() -> bool:
	return _root_clip_active


## Whether [param clip] in the action library has a root motion track.
func action_has_root_motion(clip: StringName) -> bool:
	return has_action(clip) and RootMotionBaker.find_root_track(_action_clips.get_animation(clip)) >= 0


## How much an action moves the whole body: only while it plays, only
## standing, eased in and out so the feet step into the stance.
func get_action_body_target() -> float:
	if not _action_playing or not _action_full_body:
		return 0.0
	var moving := _get_moving()
	var weight := _action_body_override if _action_body_override >= 0.0 else action_body_weight
	return weight * (1.0 - smoothstep(0.0, 1.0, moving))


## How far the legs are walking (0..1, full at action_body_moving). A
## standing turn's shuffle step is not walking: a full-body action (a braced
## guard) keeps its legs while the body turns on the spot, or its upper body
## would hang twisted off the jog's hips.
func _get_moving() -> float:
	if state != &"walk" or move_velocity.length() < 0.05:
		return 0.0
	return clampf(locomotion_blend.length() / action_body_moving, 0.0, 1.0)


## Overrides action_body_weight for the action playing now (the next
## play_action drops it).
func set_action_body_weight(weight: float) -> void:
	_action_body_override = weight


func _update_body_blend(delta: float) -> void:
	var target := get_action_body_target()
	var fade := action_body_fade_in if target > body_blend else action_body_fade_out
	body_blend = move_toward(body_blend, target, delta / maxf(fade, 0.001))


## Breathing, sway, lean and head lead for the BodyMotionModifiers.
func _update_body_motion(delta: float) -> void:
	if _body_modifiers.is_empty() or delta <= 0.0:
		return
	var alive := state != &"death" and not _ragdolling
	# Exertion builds while moving or swinging, then wears off.
	var effort := clampf(locomotion_blend.length(), 0.0, 1.0)
	effort = maxf(effort, _action_blend if _action_full_body else 0.0)
	if effort > exertion:
		exertion = move_toward(exertion, effort, delta * 0.5)
	else:
		exertion = move_toward(exertion, 0.0, delta / maxf(exertion_recovery, 0.001))
	var period := lerpf(breath_period, breath_period_exerted, exertion)
	_breath_phase = fmod(_breath_phase + delta / maxf(period, 0.1), 1.0)
	_sway_phase = fmod(_sway_phase + delta / maxf(sway_period, 0.1), 1.0)
	# In quicker than out: a sine bent towards the top.
	var breath := sin(TAU * _breath_phase)
	breath = breath * (1.0 - 0.25 * breath)
	# Sway and breath hold back under an action or a jog, which move enough.
	var calm := (1.0 - _action_blend * 0.7) * (1.0 - clampf(locomotion_blend.length(), 0.0, 1.0) * 0.6)
	var sway := deg_to_rad(sway_degrees) * sin(TAU * _sway_phase) * calm
	# Lean into the change of velocity, in the facing's frame.
	_trailing_velocity = _trailing_velocity.lerp(
		move_velocity, 1.0 - exp(-delta / maxf(lean_lag_time, 0.001))
	)
	var change := move_velocity - _trailing_velocity
	var forward := get_forward()
	var right := forward.cross(Vector3.UP)
	var limit := deg_to_rad(max_lean_degrees)
	var per := deg_to_rad(lean_degrees_per_speed)
	var target := Vector2(
		clampf(change.dot(forward) * per, -limit, limit) + get_run_lean(),
		clampf(change.dot(right) * per, -limit, limit)
	)
	if not alive:
		target = Vector2.ZERO
	_lean_velocity += ((target - body_lean) * lean_stiffness - _lean_velocity * lean_damping) * delta
	body_lean += _lean_velocity * delta
	var head_limit := deg_to_rad(head_turn_degrees)
	var head_target := clampf(turn_rate * head_turn_lead, -head_limit, head_limit)
	_head_yaw = lerpf(_head_yaw, head_target, 1.0 - exp(-12.0 * delta))
	for modifier in _body_modifiers:
		modifier.weight = 1.0 if alive else 0.0
		modifier.lean = body_lean + Vector2(0.0, sway)
		modifier.breath = breath
		modifier.breath_angle = deg_to_rad(lerpf(breath_degrees, breath_degrees_exerted, exertion)) * (0.5 + 0.5 * calm)
		modifier.head_yaw = _head_yaw


## Copies of [param library]'s clips with the hips' sideways drift removed,
## so clips downloaded without Mixamo's "In Place" option jog on the spot
## too, and centred: the hips' average spot over the clip sits on the
## body's origin (Mixamo's idle leans 5 cm to one side, which put the model
## beside its collider). Up and down bob is kept.
static func _make_in_place(library: AnimationLibrary) -> AnimationLibrary:
	if library == null:
		return null
	var clean := AnimationLibrary.new()
	for clip_name in library.get_animation_list():
		var clip := library.get_animation(clip_name).duplicate(true) as Animation
		for track in clip.get_track_count():
			if clip.track_get_type(track) != Animation.TYPE_POSITION_3D:
				continue
			if clip.track_get_path(track).get_concatenated_subnames() != "Hips":
				continue
			_remove_hips_drift(clip, track)
		# After the drift is gone: half a cycle on must be the same spot.
		if clip_name in SYMMETRIC_GAITS:
			# The armed gaits mirror the legs only: an arm carrying a weapon is
			# not its other arm's mirror.
			symmetrize_gait(clip, String(clip_name).begins_with("armed_"))
		if clip_name in STEADY_TORSO_GAITS:
			steady_torso(clip, TORSO_STEADINESS)
		clean.add_animation(clip_name, clip)
	return clean


## [param clip] mirrored across the body's centre: Left and Right bones swap
## tracks, rotations reflect in the side-to-side axis and positions flip on
## it. Works because the humanoid profile's left and right bones are mirror
## images of each other (rest = M * other side's rest * M, M = flip x).
static func mirror_clip(clip: Animation) -> Animation:
	var out := clip.duplicate(true) as Animation
	for track in out.get_track_count():
		var path := String(out.track_get_path(track))
		var colon := path.rfind(":")
		var bone := path.substr(colon + 1)
		if bone.begins_with("Left"):
			bone = "Right" + bone.substr(4)
		elif bone.begins_with("Right"):
			bone = "Left" + bone.substr(5)
		out.track_set_path(track, NodePath(path.substr(0, colon + 1) + bone))
		for key in out.track_get_key_count(track):
			var value: Variant = out.track_get_key_value(track, key)
			if value is Quaternion:
				var q: Quaternion = value
				out.track_set_key_value(track, key, Quaternion(q.x, -q.y, -q.z, q.w))
			elif value is Vector3:
				var v: Vector3 = value
				out.track_set_key_value(track, key, Vector3(-v.x, v.y, v.z))
	return out


## Makes a looping gait's two steps mirror images of each other: each pose
## is averaged with the mirror of the pose half a cycle on. The Mixamo jog
## sinks deeper on its right step and lifts the left foot off the ground
## sooner, which reads as a limp. [param legs_only]: only the hips and legs
## (the arms keep their own swing).
static func symmetrize_gait(clip: Animation, legs_only: bool = false) -> void:
	_resample_even(clip)
	var mirrored := mirror_clip(clip)
	var half := clip.length / 2.0
	for track in clip.get_track_count():
		var type := clip.track_get_type(track)
		if type not in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]:
			continue
		if legs_only and not _is_lower_body_bone(clip.track_get_path(track).get_concatenated_subnames()):
			continue
		var other := mirrored.find_track(clip.track_get_path(track), type)
		if other < 0:
			continue
		for key in clip.track_get_key_count(track):
			var time := fmod(clip.track_get_key_time(track, key) + half, clip.length)
			var value: Variant = clip.track_get_key_value(track, key)
			if type == Animation.TYPE_ROTATION_3D:
				var step: Quaternion = mirrored.rotation_track_interpolate(other, time)
				clip.track_set_key_value(track, key, (value as Quaternion).slerp(step, 0.5))
			else:
				var step: Vector3 = mirrored.position_track_interpolate(other, time)
				clip.track_set_key_value(track, key, ((value as Vector3) + step) / 2.0)


## Takes [param amount] (0..1) of the side-to-side rock out of the upper
## body of a gait: the spine turns against the hips' roll so the chest's
## lean towards either side stays nearer its average over the clip, then the
## neck does the same for the head (the clip's own neck already leans
## against the rock, and on a steady chest would tip the head the other way).
## The hips and legs keep their motion, and the chest its pitch and twist.
static func steady_torso(clip: Animation, amount: float) -> void:
	if amount <= 0.0:
		return
	var chain: Array[int] = []
	for bone in [&"Hips", &"Spine", &"Chest", &"UpperChest", &"Neck", &"Head"]:
		chain.append(clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D))
	# Spine steadies the chest (up to UpperChest), Neck the head.
	_steady_roll(clip, chain, 1, 3, amount)
	_steady_roll(clip, chain, 4, 5, amount)


## Turns the bone of rotation track chain[[param at]] about the model's front
## axis so the roll of chain[[param measure]] above it keeps only
## 1 - [param amount] of its swing about its average. Missing tracks (-1)
## count as no rotation, except that [param at] must have one.
static func _steady_roll(
	clip: Animation, chain: Array[int], at: int, measure: int, amount: float
) -> void:
	var track := chain[at]
	if track < 0:
		return
	var keys := clip.track_get_key_count(track)
	if keys == 0:
		return
	var rolls: Array[float] = []
	var mean := 0.0
	for key in keys:
		var roll := _chain_basis(clip, chain, measure, clip.track_get_key_time(track, key))
		rolls.append(atan2(roll.y.x, roll.y.y))
		mean += rolls[key]
	mean /= keys
	for key in keys:
		var parent := _chain_basis(clip, chain, at - 1, clip.track_get_key_time(track, key))
		# A turn about the model's front axis (+Z) by the roll tips the bone's
		# up back towards the average lean; carried into the bone's frame.
		var turn := Basis(Vector3.BACK, amount * (rolls[key] - mean))
		var local := Basis(clip.track_get_key_value(track, key) as Quaternion)
		var steadied := parent.inverse() * turn * parent * local
		clip.track_set_key_value(track, key, steadied.get_rotation_quaternion())


## Model-space rotation of chain[[param last]] at [param time]: the chain's
## rotation tracks, from the hips up, one on the other (-1 = no rotation).
static func _chain_basis(clip: Animation, chain: Array[int], last: int, time: float) -> Basis:
	var basis := Basis.IDENTITY
	for i in last + 1:
		if chain[i] >= 0:
			basis = basis * Basis(clip.rotation_track_interpolate(chain[i], time))
	return basis


## Re-keys every bone track of [param clip] at an even number of steps
## (about 30 a second), so half the clip lands on a key: a gait of 53 frames
## put its other step between keys and blurred the mirroring.
static func _resample_even(clip: Animation) -> void:
	var steps := maxi(roundi(clip.length * 15.0), 1) * 2
	for track in clip.get_track_count():
		var type := clip.track_get_type(track)
		if type not in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]:
			continue
		var values := []
		for step in steps + 1:
			var time := clip.length * step / steps
			values.append(
				clip.rotation_track_interpolate(track, time)
				if type == Animation.TYPE_ROTATION_3D
				else clip.position_track_interpolate(track, time)
			)
		while clip.track_get_key_count(track) > 0:
			clip.track_remove_key(track, 0)
		for step in steps + 1:
			clip.track_insert_key(track, clip.length * step / steps, values[step])


## Takes the straight-line travel out of a hips position track, then moves
## the track so its average ground spot is the origin.
static func _remove_hips_drift(clip: Animation, track: int) -> void:
	var keys := clip.track_get_key_count(track)
	if keys == 0:
		return
	var first: Vector3 = clip.track_get_key_value(track, 0)
	var last: Vector3 = clip.track_get_key_value(track, keys - 1)
	var drift := Vector3(last.x - first.x, 0.0, last.z - first.z)
	var span := clip.track_get_key_time(track, keys - 1) - clip.track_get_key_time(track, 0)
	if drift.length() < 0.05 or span <= 0.0:
		drift = Vector3.ZERO
	var values: Array[Vector3] = []
	var centre := Vector3.ZERO
	for key in keys:
		var t := 0.0
		if span > 0.0:
			t = (clip.track_get_key_time(track, key) - clip.track_get_key_time(track, 0)) / span
		var value: Vector3 = clip.track_get_key_value(track, key)
		value -= drift * t
		values.append(value)
		centre += value
	centre /= keys
	centre.y = 0.0
	for key in keys:
		clip.track_set_key_value(track, key, values[key] - centre)


## 2D blend space of the clips: [param idle] in the middle, the jogs
## ([param jog_prefix] + jog_forward ...) at the four sides.
func _make_move_space(
	idle: StringName = &"idle", jog_prefix: String = ""
) -> AnimationNodeBlendSpace2D:
	var space := AnimationNodeBlendSpace2D.new()
	space.min_space = Vector2(-1, -1)
	space.max_space = Vector2(1, 1)
	var points := {
		idle: Vector2.ZERO,
		StringName(jog_prefix + "jog_forward"): Vector2(0, 1),
		StringName(jog_prefix + "jog_backward"): Vector2(0, -1),
		StringName(jog_prefix + "jog_left"): Vector2(-1, 0),
		StringName(jog_prefix + "jog_right"): Vector2(1, 0),
	}
	for clip_name: StringName in points:
		if _locomotion_clips.has_animation(clip_name):
			var node := AnimationNodeAnimation.new()
			node.animation = clip_name
			space.add_blend_point(node, points[clip_name])
	return space


## Adds the move nodes named [param move] to [param root] and returns the
## one to read from: the bare blend space, or with the armed set
##   <move>_mix    Blend2: bare <move> | <move>_stance (armed_body)
##   <move>_stance Blend2: <move>_armed (at ease) | <move>_combat
func _add_move_nodes(root: AnimationNodeBlendTree, move: String) -> StringName:
	root.add_node(StringName(move), _make_move_space())
	var bare := StringName(move)
	if not has_armed_locomotion():
		return bare
	var idle := &"armed_idle" if _locomotion_clips.has_animation(&"armed_idle") else &"idle"
	var combat := &"combat_idle" if _locomotion_clips.has_animation(&"combat_idle") else idle
	root.add_node(StringName(move + "_armed"), _make_move_space(idle, "armed_"))
	root.add_node(StringName(move + "_combat"), _make_move_space(combat, "armed_"))
	root.add_node(StringName(move + "_stance"), AnimationNodeBlend2.new())
	root.connect_node(StringName(move + "_stance"), 0, StringName(move + "_armed"))
	root.connect_node(StringName(move + "_stance"), 1, StringName(move + "_combat"))
	root.add_node(StringName(move + "_mix"), AnimationNodeBlend2.new())
	root.connect_node(StringName(move + "_mix"), 0, bare)
	root.connect_node(StringName(move + "_mix"), 1, StringName(move + "_stance"))
	return StringName(move + "_mix")


## Blend tree: the locomotion blend space feeding a time scale, then the
## upper-body layers.
func _make_locomotion_tree_root() -> AnimationNodeBlendTree:
	var root := AnimationNodeBlendTree.new()
	var move := _add_move_nodes(root, "move")
	root.add_node(&"speed", AnimationNodeTimeScale.new())
	root.connect_node(&"speed", 0, move)
	var last := &"speed"
	for pose: StringName in [&"shield_backpedal", &"dual_backpedal"]:
		if not _locomotion_clips.has_animation(pose):
			continue
		var clip_name := StringName(String(pose) + "_clip")
		var clip := AnimationNodeAnimation.new()
		clip.animation = pose
		root.add_node(clip_name, clip)
		var carry := AnimationNodeBlend2.new()
		_filter(carry, _is_left_arm_bone)
		root.add_node(pose, carry)
		root.connect_node(pose, 0, last)
		root.connect_node(pose, 1, clip_name)
		last = pose
	if _action_clips != null and not _action_clips.get_animation_list().is_empty():
		last = _add_action_nodes(root, last)
	root.connect_node(&"output", 0, last)
	return root


## Upper-body layers over [param input], bottom to top:
##   armed_upper, armed  the weapon arm into the armed idle, the shoulder and
##                       upper arm only partly so the arm swings with the jog
##   action (x2)         one-shots for play_action, the whole body
##   legs                puts the locomotion back on the hips and legs, all of
##                       it while moving (see action_body_weight)
##   spine               puts part of the locomotion back on the spine bones
## Returns the last node.
func _add_action_nodes(root: AnimationNodeBlendTree, input: StringName) -> StringName:
	var first := "actions/" + String(_action_clips.get_animation_list()[0])
	var last := input
	var idle_clip := AnimationNodeAnimation.new()
	idle_clip.animation = "actions/" + String(_armed_clip) if _armed_clip != &"" else first
	root.add_node(&"armed_idle_pose_clip", idle_clip)
	root.add_node(&"armed_idle_pose", AnimationNodeBlend2.new())
	root.connect_node(&"armed_idle_pose", 0, last)
	root.connect_node(&"armed_idle_pose", 1, &"armed_idle_pose_clip")
	last = &"armed_idle_pose"
	for layer: Array in [
		[&"armed_upper", _is_weapon_upper_arm_bone], [&"armed", _is_weapon_forearm_bone]
	]:
		var armed_name: StringName = layer[0]
		var clip_name := StringName(String(armed_name) + "_clip")
		var armed_clip := AnimationNodeAnimation.new()
		armed_clip.animation = "actions/" + String(_armed_clip) if _armed_clip != &"" else first
		root.add_node(clip_name, armed_clip)
		var armed := AnimationNodeBlend2.new()
		_filter(armed, layer[1])
		root.add_node(armed_name, armed)
		root.connect_node(armed_name, 0, last)
		root.connect_node(armed_name, 1, clip_name)
		last = armed_name
	# Two one-shots, so a new action blends from the running one: re-firing a
	# single one-shot would restart its blend from the locomotion pose.
	for slot in 2:
		var clip_node := _slot_node("action_clip", slot)
		var seek_node := _slot_node("action_seek", slot)
		var speed_node := _slot_node("action_speed", slot)
		var shot_node := _slot_node("action", slot)
		var clip := AnimationNodeAnimation.new()
		clip.animation = first
		root.add_node(clip_node, clip)
		root.add_node(seek_node, AnimationNodeTimeSeek.new())
		root.connect_node(seek_node, 0, clip_node)
		root.add_node(speed_node, AnimationNodeTimeScale.new())
		root.connect_node(speed_node, 0, seek_node)
		var shot := AnimationNodeOneShot.new()
		_filter(shot, _is_action_bone)
		shot.fadein_curve = _get_ease_curve()
		shot.fadeout_curve = _get_ease_curve()
		root.add_node(shot_node, shot)
		root.connect_node(shot_node, 0, last)
		root.connect_node(shot_node, 1, speed_node)
		last = shot_node
	# More copies of the locomotion, run in step with the first (a node's
	# output can't feed two others). With no action they change nothing.
	for layer: Array in [[&"legs", _is_lower_body_bone], [&"spine", _is_spine_bone]]:
		var layer_name: StringName = layer[0]
		var move_node := StringName(String(layer_name) + "_move")
		var speed_node := StringName(String(layer_name) + "_speed")
		var move_out := _add_move_nodes(root, String(move_node))
		root.add_node(speed_node, AnimationNodeTimeScale.new())
		root.connect_node(speed_node, 0, move_out)
		var blend := AnimationNodeBlend2.new()
		_filter(blend, layer[1])
		root.add_node(layer_name, blend)
		root.connect_node(layer_name, 0, last)
		root.connect_node(layer_name, 1, speed_node)
		last = layer_name
	return last


## Ease in and out (smoothstep) for the one-shot fades: a linear fade starts
## and stops with a jolt.
static func _get_ease_curve() -> Curve:
	if _ease_curve == null:
		_ease_curve = Curve.new()
		# Flat ends on the unit square: a cubic Hermite, i.e. smoothstep.
		_ease_curve.add_point(Vector2(0.0, 0.0), 0.0, 0.0)
		_ease_curve.add_point(Vector2(1.0, 1.0), 0.0, 0.0)
	return _ease_curve


## Limits [param node] to the bones that pass [param test].
func _filter(node: AnimationNode, test: Callable) -> void:
	node.filter_enabled = true
	for path in _bone_track_paths(test):
		node.set_filter_path(path, true)


## Name of slot [param slot]'s copy of an action node.
static func _slot_node(base: String, slot: int) -> StringName:
	return StringName(base if slot == 0 else base + "_top")


func _request_action(slot: int, request: int) -> void:
	for tree in _locomotion_trees:
		tree.set("parameters/%s/request" % _slot_node("action", slot), request)


func _is_slot_active(slot: int) -> bool:
	for tree in _locomotion_trees:
		if tree.get("parameters/%s/active" % _slot_node("action", slot)):
			return true
	return false


## Track paths (e.g. %GeneralSkeleton:RightHand) in the clips whose bone
## passes [param test].
func _bone_track_paths(test: Callable) -> Array[NodePath]:
	var paths: Array[NodePath] = []
	var seen := {}
	for library: AnimationLibrary in [_locomotion_clips, _action_clips]:
		if library == null:
			continue
		for clip_name in library.get_animation_list():
			var clip := library.get_animation(clip_name)
			for track in clip.get_track_count():
				var path := clip.track_get_path(track)
				var key := String(path)
				if seen.has(key):
					continue
				seen[key] = true
				if test.call(path.get_concatenated_subnames()):
					paths.append(path)
	return paths


static func _is_upper_body_bone(bone: String) -> bool:
	if bone == "" or bone == "Root" or bone == "Hips":
		return false
	for leg in ["UpperLeg", "LowerLeg", "Foot", "Toes"]:
		if bone.ends_with(leg):
			return false
	return true


## Every bone a clip moves except the root: actions may move the hips too.
static func _is_action_bone(bone: String) -> bool:
	return bone != "" and bone != "Root"


static func _is_lower_body_bone(bone: String) -> bool:
	return _is_action_bone(bone) and not _is_upper_body_bone(bone)


static func _is_spine_bone(bone: String) -> bool:
	return StringName(bone) in TorsoAimModifier.SPINE


## The right arm (weapons are held right-handed), in two halves.
static func _is_weapon_upper_arm_bone(bone: String) -> bool:
	return bone == "RightShoulder" or bone == "RightUpperArm"


static func _is_left_arm_bone(bone: String) -> bool:
	return bone.begins_with("Left") and _is_upper_body_bone(bone)


static func _is_weapon_forearm_bone(bone: String) -> bool:
	return (
		bone.begins_with("Right")
		and _is_upper_body_bone(bone)
		and not _is_weapon_upper_arm_bone(bone)
	)


## Copy of [param library] plus a reversed copy of each clip
## ("<name>_reversed"), shared between every model using the libraries.
static func _with_reversed(library: AnimationLibrary) -> AnimationLibrary:
	if library == null:
		return null
	if _reversed_cache.has(library):
		return _reversed_cache[library]
	var out := AnimationLibrary.new()
	for clip_name in library.get_animation_list():
		var clip := library.get_animation(clip_name)
		out.add_animation(clip_name, clip)
		out.add_animation(StringName(String(clip_name) + "_reversed"), _reverse_clip(clip))
	_reversed_cache[library] = out
	return out


## Yaw (model space) of the chest and the head in [param clip] at [param time].
static func get_clip_yaws(clip: Animation, time: float) -> Vector2:
	var pose := Quaternion.IDENTITY
	var yaws := Vector2.ZERO
	for bone: String in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"]:
		# The humanoid rests all face the front, so poses just multiply.
		var track := _rotation_track(clip, bone)
		if track >= 0:
			pose *= clip.rotation_track_interpolate(track, clampf(time, 0.0, clip.length))
		if bone == "UpperChest":
			yaws.x = TorsoAimModifier.yaw_of(Basis(pose))
	yaws.y = TorsoAimModifier.yaw_of(Basis(pose))
	return yaws


static func _rotation_track(clip: Animation, bone: String) -> int:
	for track in clip.get_track_count():
		if (
			clip.track_get_type(track) == Animation.TYPE_ROTATION_3D
			and clip.track_get_path(track).get_concatenated_subnames() == bone
		):
			return track
	return -1


static func _reverse_clip(clip: Animation) -> Animation:
	var out := Animation.new()
	out.length = clip.length
	out.loop_mode = Animation.LOOP_NONE
	for track in clip.get_track_count():
		var type := clip.track_get_type(track)
		var t := out.add_track(type)
		out.track_set_path(t, clip.track_get_path(track))
		out.track_set_interpolation_type(t, clip.track_get_interpolation_type(track))
		for key in clip.track_get_key_count(track):
			out.track_insert_key(
				t,
				clip.length - clip.track_get_key_time(track, key),
				clip.track_get_key_value(track, key)
			)
	return out


# --- Actions (one-off clips over the locomotion) ------------------------------


func has_action(clip: StringName) -> bool:
	return _action_clips != null and clip != &"" and _action_clips.has_animation(clip)


## Length in seconds of the action clip [param clip] (0 if missing).
func get_action_length(clip: StringName) -> float:
	return _action_clips.get_animation(clip).length if has_action(clip) else 0.0


## Plays [param clip] over the locomotion from [param from] seconds at
## [param action_speed] (0 holds the pose). The upper body blends in over
## [param fade_in] and out over [param fade_out] at the end or on
## stop_action. Returns an id: a later play_action replaces this one, which
## shows as get_action_serial() no longer matching. 0 = clip missing.
func play_action(
	clip: StringName,
	from: float = 0.0,
	action_speed: float = 1.0,
	reverse: bool = false,
	fade_in: float = 0.12,
	fade_out: float = 0.2
) -> int:
	if not has_action(clip):
		return 0
	_action_serial += 1
	_action_clip = clip
	_action_full_body = clip not in upper_body_actions
	_action_body_override = -1.0
	_action_time = from
	_action_speed = action_speed
	var anim := "actions/" + String(clip) + ("_reversed" if reverse else "")
	_aim_from = _aim_yaws
	_aim_mix = 0.0 if _action_blend > 0.0 else 1.0
	_aim_clip = _action_clips.get_animation(
		StringName(String(clip) + ("_reversed" if reverse else ""))
	)
	_aim_fade_in = fade_in
	_aim_fade_out = fade_out
	# Over a running action: on top it fades in; underneath it starts at
	# full weight while the one on top fades away.
	var covering := _is_slot_active(_action_slot)
	_action_slot = 1 - _action_slot if covering else 0
	var under := covering and _action_slot == 0
	_cover_left = fade_in + COVER_MARGIN if covering and not under else 0.0
	for tree in _locomotion_trees:
		var root := tree.tree_root as AnimationNodeBlendTree
		var clip_node := root.get_node(_slot_node("action_clip", _action_slot)) as AnimationNodeAnimation
		clip_node.animation = anim
		var shot := root.get_node(_slot_node("action", _action_slot)) as AnimationNodeOneShot
		shot.fadein_time = 0.0 if under else fade_in
		shot.fadeout_time = fade_out
		if under:
			(root.get_node(_slot_node("action", 1)) as AnimationNodeOneShot).fadeout_time = fade_in
		tree.set("parameters/%s/seek_request" % _slot_node("action_seek", _action_slot), from)
		tree.set("parameters/%s/scale" % _slot_node("action_speed", _action_slot), action_speed)
	_request_action(_action_slot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
	if under:
		_request_action(1, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	_play_root_motion(StringName(String(clip) + ("_reversed" if reverse else "")), from, action_speed)
	return _action_serial


## Starts the root motion tree on [param anim] (the action clip being played)
## at [param from], or stops extracting when the clip has no root motion.
func _play_root_motion(anim: StringName, from: float, action_speed: float) -> void:
	_root_clip_active = false
	if _root_tree == null or not root_motion_enabled:
		return
	var library := _root_tree.get_animation_library(&"")
	if library == null or not library.has_animation(anim):
		return
	var root := _root_tree.tree_root as AnimationNodeBlendTree
	(root.get_node(&"clip") as AnimationNodeAnimation).animation = anim
	_root_tree.set(&"parameters/seek/seek_request", from)
	_root_tree.set(&"parameters/speed/scale", action_speed)
	# Take the seek now, with no time passing: the jump to [param from] is
	# not motion.
	_root_tree.advance(0.0)
	_root_tree.get_root_motion_position()
	_root_clip_active = true
	_root_clip_length = library.get_animation(anim).length


func set_action_speed(action_speed: float) -> void:
	_action_speed = action_speed
	for tree in _locomotion_trees:
		tree.set("parameters/%s/scale" % _slot_node("action_speed", _action_slot), action_speed)
	if _root_tree != null:
		_root_tree.set(&"parameters/speed/scale", action_speed)


## Fades the current action out.
func stop_action() -> void:
	if _action_clip == &"":
		return
	_action_clip = &""
	# The body stays where the clip took it; the fade-out moves only the bones.
	_root_clip_active = false
	_request_action(_action_slot, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)
	if _cover_left > 0.0:
		_cover_left = 0.0
		_request_action(0, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


func get_action_serial() -> int:
	return _action_serial


## The clip play_action last started ("" once stopped).
func get_action_clip() -> StringName:
	return _action_clip


## Seconds into the current action clip (counted from play_action).
func get_action_time() -> float:
	return _action_time


## Holds the weapon arm in [param clip] (an armed idle) over the locomotion;
## "" lets the arm swing with the locomotion again. Blends over armed_blend_time.
## [param full_body]: the locomotion's whole-body armed set plays instead
## (armed idles and jogs made with the weapon in hand), when it has one.
func set_armed_idle(clip: StringName, full_body: bool = false, idle_full_body: bool = false) -> void:
	if clip != &"" and not has_action(clip):
		clip = &""
	_armed_clip = clip
	_armed_full_body = full_body
	_armed_idle_full_body = idle_full_body
	if clip == &"":
		return
	for tree in _locomotion_trees:
		var root := tree.tree_root as AnimationNodeBlendTree
		for node: StringName in [&"armed_upper_clip", &"armed_clip", &"armed_idle_pose_clip"]:
			(root.get_node(node) as AnimationNodeAnimation).animation = "actions/" + String(clip)


func get_armed_blend() -> float:
	return _armed_blend


## Weight of the action layer now (0 = locomotion only).
func get_action_blend() -> float:
	return _action_blend


## Follows the one-shot's fades, and turns the chest to the aim plus part of
## the turn the action's own chest makes.
func _update_torso_aim(delta: float) -> void:
	var playing := _action_clip != &"" and _aim_clip != null
	# A looping clip (a held guard) plays until stopped: it never nears its end.
	var looping := playing and _aim_clip.loop_mode != Animation.LOOP_NONE
	if playing and not looping and _action_speed > 0.0:
		# A one-shot starts fading out before its clip ends.
		playing = (_aim_clip.length - _action_time) / _action_speed > _aim_fade_out
	_action_playing = playing
	var fade := _aim_fade_in if playing else _aim_fade_out
	_action_blend = move_toward(_action_blend, 1.0 if playing else 0.0, delta / maxf(fade, 0.001))
	_aim_mix = move_toward(_aim_mix, 1.0, delta / maxf(_aim_fade_in, 0.001))
	if _action_blend > 0.0 and _aim_clip != null:
		var clip_time := fposmod(_action_time, _aim_clip.length) if looping else _action_time
		var yaws := get_clip_yaws(_aim_clip, clip_time)
		# With the legs in the action its hips turn too: the whole turn is
		# the clip's own, nothing wrings the waist.
		var body := smoothstep(0.0, 1.0, body_blend)
		var twist := lerpf(action_twist, 1.0, body)
		var limit := lerpf(deg_to_rad(action_twist_limit_degrees), PI, body)
		yaws = Vector2(clampf(yaws.x * twist, -limit, limit), clampf(yaws.y * twist, -limit, limit))
		_aim_yaws = _aim_from.lerp(yaws, _aim_mix)
	for modifier in _torso_modifiers:
		modifier.chest_yaw = _aim_yaws.x
		modifier.head_yaw = _aim_yaws.y
		modifier.weight = 0.0 if _ragdolling else _action_blend


func _rebuild_locomotion() -> void:
	for tree in _locomotion_trees:
		tree.get_parent().remove_child(tree)
		tree.queue_free()
	_locomotion_trees.clear()
	_free_root_tree()
	locomotion_blend = Vector2.ZERO
	for pivot in [_capture_pivot, _shadow_pivot]:
		if pivot.get_child(0).get_child_count() > 0:
			_add_locomotion(pivot.get_child(0).get_child(0) as Node3D)


func _add_locomotion(model: Node3D) -> void:
	if _locomotion_clips == null or _locomotion_clips.get_animation_list().is_empty():
		return
	var tree := AnimationTree.new()
	tree.name = "Locomotion"
	# Advanced by hand (_advance_trees) on this body's own clock.
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.add_animation_library(&"", _locomotion_clips)
	if _action_clips != null:
		tree.add_animation_library(&"actions", _action_clips)
	tree.tree_root = _make_locomotion_tree_root()
	model.add_child(tree)
	tree.root_node = NodePath("..")
	tree.active = not _ragdolling
	_locomotion_trees.append(tree)
	if model.get_parent().get_parent() == _shadow_pivot:
		_add_root_tree(model)


## The root motion tree on the game-world copy [param model]: the action
## clips' root motion tracks only, seek > speed > clip, extracted with
## AnimationTree.root_motion_track.
func _add_root_tree(model: Node3D) -> void:
	_free_root_tree()
	var library := _root_library(_action_clips)
	if library == null:
		return
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	_root_skeleton = skeletons[0] as Skeleton3D
	var root := AnimationNodeBlendTree.new()
	var clip := AnimationNodeAnimation.new()
	clip.animation = library.get_animation_list()[0]
	clip.play_mode = AnimationNodeAnimation.PLAY_MODE_FORWARD
	root.add_node(&"clip", clip)
	root.add_node(&"seek", AnimationNodeTimeSeek.new())
	root.connect_node(&"seek", 0, &"clip")
	root.add_node(&"speed", AnimationNodeTimeScale.new())
	root.connect_node(&"speed", 0, &"seek")
	root.connect_node(&"output", 0, &"speed")
	_root_tree = AnimationTree.new()
	_root_tree.name = "RootMotionTree"
	_root_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_root_tree.add_animation_library(&"", library)
	_root_tree.tree_root = root
	_root_tree.root_motion_track = ROOT_MOTION_TRACK
	model.add_child(_root_tree)
	_root_tree.root_node = NodePath("..")
	_root_tree.active = not _ragdolling
	_root_clip_active = false
	_root_motion = Vector3.ZERO


func _free_root_tree() -> void:
	if _root_tree != null and is_instance_valid(_root_tree):
		_root_tree.get_parent().remove_child(_root_tree)
		_root_tree.queue_free()
	_root_tree = null
	_root_skeleton = null
	_root_clip_active = false


## The clips of [param library] that have root motion, each cut down to its
## root motion track. Null when none has any. Cached per library.
static func _root_library(library: AnimationLibrary) -> AnimationLibrary:
	if library == null:
		return null
	if _root_library_cache.has(library):
		return _root_library_cache[library]
	var out := AnimationLibrary.new()
	for clip_name in library.get_animation_list():
		var clip := library.get_animation(clip_name)
		var track := RootMotionBaker.find_root_track(clip)
		if track < 0:
			continue
		var only := Animation.new()
		only.length = clip.length
		only.loop_mode = Animation.LOOP_NONE
		clip.copy_track(track, only)
		out.add_animation(clip_name, only)
	var result: AnimationLibrary = out if not out.get_animation_list().is_empty() else null
	_root_library_cache[library] = result
	return result


func _has_animation(anim: StringName) -> bool:
	for player in _animation_players:
		if player.has_animation(anim):
			return true
	return false


# --- Building ---------------------------------------------------------------


func _build() -> void:
	_capture = SubViewport.new()
	_capture.name = "Capture"
	_capture.own_world_3d = true
	_capture.transparent_bg = true
	_capture.msaa_3d = Viewport.MSAA_DISABLED
	_capture.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_capture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_capture.positional_shadow_atlas_size = 0
	add_child(_capture)

	_capture_camera = Camera3D.new()
	_capture_camera.name = "Camera"
	_capture_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_capture_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_capture_camera.near = 1.0
	_capture_camera.far = 40.0
	_capture_camera.environment = _make_capture_environment()
	_capture.add_child(_capture_camera)

	_capture_pivot = _make_pivot("Pivot")
	_capture.add_child(_capture_pivot)
	_shadow_pivot = _make_pivot("ShadowPivot")
	add_child(_shadow_pivot)

	_display_material = ShaderMaterial.new()
	_display_material.shader = preload("res://components/visuals/pixel_display.gdshader")
	_display_material.set_shader_parameter(&"outline", outline_enabled)
	_display_material.set_shader_parameter(&"outline_color", outline_color)
	_display_material.set_shader_parameter(&"glow_halo", glow_halo)
	_display = MeshInstance3D.new()
	_display.name = "Display"
	_display.mesh = QuadMesh.new()
	_display.material_override = _display_material
	_display.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_display)
	_display_material.set_shader_parameter(&"image", _capture.get_texture())
	_apply_pixel_mode()

	_resize_capture()
	_rebuild_models()
	_sync_capture()


func _make_pivot(pivot_name: String) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	var fall := Node3D.new()
	fall.name = "Fall"
	pivot.add_child(fall)
	return pivot


## Plain environment for the private world: transparent background, no
## tonemapping, so the toon colours land in the texture unchanged.
func _make_capture_environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	return env


func _rebuild_models() -> void:
	_materials.clear()
	_void_materials.clear()
	_base_emission.clear()
	_material_sources.clear()
	_imported_albedo.clear()
	_imported_emission.clear()
	_animation_players.clear()
	_locomotion_trees.clear()
	# Freed with the models below.
	_root_tree = null
	_root_skeleton = null
	_root_clip_active = false
	_fist_modifiers.clear()
	_torso_modifiers.clear()
	_body_modifiers.clear()
	_recoil_modifiers.clear()
	for pivot in [_capture_pivot, _shadow_pivot]:
		for old in pivot.get_child(0).get_children():
			old.free()
	if model_scene != null:
		_add_model(_capture_pivot, true)
		_add_model(_shadow_pivot, false)
	_sync_light()
	_rebuild_glows()
	models_rebuilt.emit()


## The model copy that is drawn (inside the capture world), or null.
func get_model() -> Node3D:
	if _capture_pivot == null or _capture_pivot.get_child(0).get_child_count() == 0:
		return null
	return _capture_pivot.get_child(0).get_child(0) as Node3D


func _add_model(pivot: Node3D, for_capture: bool) -> void:
	var model := model_scene.instantiate() as Node3D
	model.name = "Model"
	pivot.get_child(0).add_child(model)
	for player in model.find_children("*", "AnimationPlayer", true, false):
		_animation_players.append(player)
	# The root motion track animates this empty node; with it every copy's
	# trees resolve the track.
	var root_motion := Node3D.new()
	root_motion.name = String(ROOT_MOTION_TRACK)
	model.add_child(root_motion)
	_add_locomotion(model)
	_add_modifiers(model)
	dress(model, for_capture)


# --- Fists --------------------------------------------------------------------


## Closes ([param closed] true) or opens the hand on [param side]
## (&"Left" or &"Right"). The mitten hands have one finger bone that no clip
## moves, so this is how a hand grips a weapon or makes a fist.
func set_fist(side: StringName, closed: bool, gripping: bool = false) -> void:
	_fist_target[side] = 1.0 if closed else 0.0
	if closed:
		_fist_grip[side] = gripping


## How closed the hand on [param side] is now, 0 (open) to 1 (fist).
func get_fist(side: StringName) -> float:
	return _fist.get(side, 0.0)


func _add_modifiers(model: Node3D) -> void:
	var skeletons := model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var body := BodyMotionModifier.new()
	body.name = "BodyMotion"
	skeletons[0].add_child(body)
	_body_modifiers.append(body)
	var recoil_modifier := HitRecoilModifier.new()
	recoil_modifier.name = "HitRecoil"
	skeletons[0].add_child(recoil_modifier)
	_recoil_modifiers.append(recoil_modifier)
	var torso := TorsoAimModifier.new()
	torso.name = "TorsoAim"
	skeletons[0].add_child(torso)
	_torso_modifiers.append(torso)
	var modifier := FistModifier.new()
	modifier.name = "Fists"
	skeletons[0].add_child(modifier)
	_fist_modifiers.append(modifier)


func _update_fists(delta: float) -> void:
	var step := delta / maxf(fist_time, 0.001)
	for side: StringName in _fist:
		_fist[side] = move_toward(_fist[side], _fist_target[side], step)
	var relaxed := lerpf(hand_relaxed, hand_relaxed_jog, clampf(locomotion_blend.length(), 0.0, 1.0))
	for modifier in _fist_modifiers:
		modifier.amounts = _fist.duplicate()
		modifier.gripping = _fist_grip.duplicate()
		modifier.relaxed = relaxed


## Every copy of the model: [[model, for_capture], ...]. The capture copy is
## the one that is drawn; the other only casts the shadow. Anything attached
## to the model (a held weapon) must be added to each and passed to [method dress].
func get_model_copies() -> Array:
	var copies := []
	for pair in [[_capture_pivot, true], [_shadow_pivot, false]]:
		var pivot: Node3D = pair[0]
		if pivot != null and pivot.get_child(0).get_child_count() > 0:
			copies.append([pivot.get_child(0).get_child(0), pair[1]])
	return copies


## Gives the geometry under [param root] the look of the copy it is on: toon
## shading in the capture copy, shadow-only in the shadow copy.
func dress(root: Node, for_capture: bool) -> void:
	var nodes := root.find_children("*", "GeometryInstance3D", true, false)
	if root is GeometryInstance3D:
		nodes.append(root)
	# Without pixel art the copy in the game world is the drawn one.
	var drawn := for_capture != (pixel_mode == PixelMode.OFF)
	for node in nodes:
		var geometry := node as GeometryInstance3D
		if drawn:
			geometry.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				if cast_shadow and not for_capture
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			if geometry is MeshInstance3D:
				_apply_toon(geometry as MeshInstance3D, for_capture)
		else:
			geometry.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				if cast_shadow
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			geometry.visible = cast_shadow


## Replaces each surface's imported material with the toon shader, keeping
## its colour, glow and glossiness.
func _apply_toon(mesh_instance: MeshInstance3D, in_capture: bool = true) -> void:
	if mesh_instance.mesh == null:
		return
	for surface in mesh_instance.mesh.get_surface_count():
		var source := mesh_instance.get_active_material(surface) as BaseMaterial3D
		var toon := ShaderMaterial.new()
		var is_void := (
			source != null and not void_surface.is_empty() and source.resource_name == void_surface
		)
		if is_void:
			toon.shader = preload("res://components/visuals/void_skin.gdshader")
			toon.set_meta(&"in_capture", in_capture)
			_void_materials.append(toon)
		else:
			toon.shader = preload("res://components/visuals/toon_model.gdshader")
			toon.set_shader_parameter(&"glow_boost", 1.0 if in_capture else bloom_boost)
		var albedo := Color.WHITE
		var emission := Color.BLACK
		var glossy := false
		var vertex_color := false
		if source != null:
			albedo = source.albedo_color
			if source.emission_enabled:
				emission = source.emission * source.emission_energy_multiplier
			glossy = source.roughness < 0.4
			vertex_color = source.vertex_color_use_as_albedo
		toon.set_shader_parameter(&"albedo", albedo)
		toon.set_shader_parameter(&"use_vertex_color", vertex_color)
		toon.set_shader_parameter(&"emission", emission * emission_strength)
		_base_emission.append(emission)
		_material_sources.append(StringName(source.resource_name) if source != null else &"")
		_imported_albedo.append(albedo)
		_imported_emission.append(emission)
		toon.set_shader_parameter(&"emission_depth_bias", emission_depth_bias)
		toon.set_shader_parameter(&"bands", toon_bands)
		toon.set_shader_parameter(&"shadow_brightness", shadow_brightness)
		toon.set_shader_parameter(&"shadow_tint", shadow_tint)
		toon.set_shader_parameter(&"specular_strength", specular_strength if glossy else 0.0)
		mesh_instance.set_surface_override_material(surface, toon)
		_materials.append(toon)
		if is_void:
			_set_void_params(toon)


# --- Pixel mode and void skin -------------------------------------------------


## Shows the display and runs the capture only in the pixel art modes.
func _apply_pixel_mode() -> void:
	if _display == null:
		return
	var off := pixel_mode == PixelMode.OFF
	_display.visible = not off
	_capture.render_target_update_mode = (
		SubViewport.UPDATE_DISABLED if off else SubViewport.UPDATE_ALWAYS
	)
	_update_display_outline()
	_update_bloom()


## The void skin materials (one per void surface per drawn copy).
func get_void_materials() -> Array[ShaderMaterial]:
	return _void_materials


func _set_void_params(material: ShaderMaterial) -> void:
	material.set_shader_parameter(&"rim_color", void_rim_color)
	# Inside a capture the outline carries most of the rim; the pixelated
	# fresnel rim alone reads as scattered dots.
	var in_capture: bool = material.get_meta(&"in_capture", false)
	material.set_shader_parameter(
		&"rim_strength", void_rim_strength * (CAPTURE_RIM_SCALE if in_capture else 1.0)
	)
	material.set_shader_parameter(&"rim_width", void_rim_width)
	material.set_shader_parameter(&"rim_cap", CAPTURE_RIM_CAP if in_capture else SCENE_RIM_CAP)


func _update_void_params() -> void:
	for material in _void_materials:
		_set_void_params(material)
	_update_display_outline()


## A void's pixel outline is its rim glow, dimmed.
func _update_display_outline() -> void:
	if _display_material == null:
		return
	var outline := outline_color
	if not void_surface.is_empty() and void_rim_strength > 0.0:
		outline = void_rim_color.darkened(VOID_OUTLINE_DARKEN)
	_display_material.set_shader_parameter(&"outline_color", outline)


func _update_bloom() -> void:
	if _display_material != null:
		_display_material.set_shader_parameter(&"glow_boost", bloom_boost)
	if pixel_mode == PixelMode.OFF:
		for material in _materials:
			if not material in _void_materials:
				material.set_shader_parameter(&"glow_boost", bloom_boost)


# --- Soft eye glow ----------------------------------------------------------


## The soft glow quads, one per glowing spot (two eyes = two glows).
func get_glows() -> Array[Node3D]:
	return _glows


## Points that follow each glowing spot on the model (on the head bone).
func get_glow_anchors() -> Array[Node3D]:
	return _glow_anchors


## Current glow strength after facing and death fades.
func get_glow_intensity() -> float:
	return _glow_material.get_shader_parameter(&"intensity") if _glow_material != null else 0.0


## Glow follows the facing: full when the eyes face the camera, gone when
## they face away, and off once dead. Drawn in 3D it goes by where the head
## points (attacks and draws turn the head away from the body), and it is
## gone by the time the camera is side on: the halo would hang in the air
## past the face. The head hides it from behind (it is depth tested).
func _update_glow() -> void:
	if _glow_material == null:
		return
	var camera := _get_camera()
	var to_camera := camera.global_basis.z if camera != null else Vector3.BACK
	to_camera.y = 0.0
	var forward := get_forward()
	var fade_from := -0.25
	var fade_to := 0.35
	if pixel_mode == PixelMode.OFF:
		forward = _head_forward()
		fade_from = GLOW_SIDE_ON
		fade_to = GLOW_FULL
	forward.y = 0.0
	var facing_amount := (
		forward.normalized().dot(to_camera.normalized())
		if to_camera.length_squared() > 0.0001 and forward.length_squared() > 0.0001
		else 1.0
	)
	var amount := smoothstep(fade_from, fade_to, facing_amount) * (1.0 - _death)
	_glow_material.set_shader_parameter(&"intensity", soft_glow * amount)
	# The pixel image is an orthographic projection onto the display quad's
	# plane, so put each glow where its eye lands on that plane (not at the
	# eye's true 3D spot, which the perspective camera would show a few
	# pixels off), then a little towards the camera so it draws on top.
	if _display == null:
		return
	if pixel_mode == PixelMode.OFF:
		# Drawn in 3D the glows ride on their anchors (see _rebuild_glows).
		return
	var normal := _display.global_basis.z.normalized()
	var plane_point := _display.global_position
	for i in _glows.size():
		var eye := _glow_anchors[i].global_position
		var on_plane := eye - normal * (eye - plane_point).dot(normal)
		_glows[i].global_position = on_plane + normal * 0.05


func _rebuild_glows() -> void:
	for node in _glows + _glow_anchors:
		if is_instance_valid(node):
			node.free()
	_glows.clear()
	_glow_anchors.clear()
	if soft_glow <= 0.0 or _shadow_pivot == null:
		return
	var model := (
		_shadow_pivot.get_child(0).get_child(0) as Node3D
		if _shadow_pivot.get_child(0).get_child_count() > 0
		else null
	)
	if model == null:
		return
	var spots := _find_glow_spots(model)
	if spots.is_empty():
		return
	_glow_material = ShaderMaterial.new()
	_glow_material.shader = preload("res://components/visuals/eye_glow.gdshader")
	_glow_material.set_shader_parameter(&"radius", soft_glow_radius)
	_glow_material.set_shader_parameter(&"pull", GLOW_PULL if pixel_mode == PixelMode.OFF else 0.0)
	_spot_color = spots[0][1]
	_glow_material.set_shader_parameter(
		&"glow_color", _full_hue(glow_color if glow_color.a > 0.0 else _spot_color)
	)
	var skeleton := model.find_children("*", "Skeleton3D", true, false)
	for spot in spots:
		var glow := MeshInstance3D.new()
		glow.name = "EyeGlow"
		var quad := QuadMesh.new()
		quad.size = Vector2(2, 2)
		quad.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
		glow.mesh = quad
		glow.material_override = _glow_material
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var anchor := Node3D.new()
		anchor.name = "GlowAnchor"
		var world_pos: Vector3 = spot[0]
		if not skeleton.is_empty():
			_attach_to_nearest_bone(skeleton[0] as Skeleton3D, anchor, world_pos)
		else:
			model.add_child(anchor)
			anchor.global_position = world_pos
		if pixel_mode == PixelMode.OFF:
			# Drawn in 3D: on the eye itself, moving with the head in the same
			# frame (placing it from _process ran a frame behind the
			# animation, so it trailed the eye), pulled a little towards the
			# camera in the shader.
			anchor.add_child(glow)
		else:
			glow.top_level = true
			add_child(glow)
		_glows.append(glow)
		_glow_anchors.append(anchor)
	_update_glow()


## Where the head the glows hang on points, in world space (the model's
## forward without glows).
func _head_forward() -> Vector3:
	if _glow_anchors.is_empty() or not _glow_anchors[0].has_meta(&"head_forward"):
		return get_forward()
	var attachment := _glow_anchors[0].get_parent() as Node3D
	return attachment.global_basis * (_glow_anchors[0].get_meta(&"head_forward") as Vector3)


## Follows the nearest bone (the head), so the glow moves with animations.
func _attach_to_nearest_bone(skeleton: Skeleton3D, glow: Node3D, world_pos: Vector3) -> void:
	var local := skeleton.global_transform.affine_inverse() * world_pos
	var best := -1
	var best_distance := INF
	for bone in skeleton.get_bone_count():
		var distance := skeleton.get_bone_global_rest(bone).origin.distance_to(local)
		if distance < best_distance:
			best_distance = distance
			best = bone
	var attachment := BoneAttachment3D.new()
	attachment.name = "GlowAttachment"
	attachment.bone_name = skeleton.get_bone_name(best)
	skeleton.add_child(attachment)
	attachment.add_child(glow)
	var rest := skeleton.get_bone_global_rest(best)
	glow.position = rest.affine_inverse() * local
	# The model's forward (+Z) in the bone's own space, for _head_forward.
	glow.set_meta(&"head_forward", (rest.basis.inverse() * Vector3.BACK).normalized())


## Centres of the glowing (emissive) surfaces in world space, split left and
## right of the model's centre line so two eyes give two spots.
## Returns [[position, emission colour], ...].
func _find_glow_spots(model: Node3D) -> Array:
	var spots := []
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			# The imported material: the drawn copy's own is replaced by toon.
			var source := mesh_instance.mesh.surface_get_material(surface) as BaseMaterial3D
			if source == null:
				source = mesh_instance.get_active_material(surface) as BaseMaterial3D
			if source == null or not source.emission_enabled:
				continue
			var vertices: PackedVector3Array = mesh_instance.mesh.surface_get_arrays(surface)[
				Mesh.ARRAY_VERTEX
			]
			var sides := {-1: [Vector3.ZERO, 0], 1: [Vector3.ZERO, 0]}
			for v in vertices:
				var side := -1 if v.x < 0.0 else 1
				sides[side][0] += v
				sides[side][1] += 1
			for side in sides:
				if sides[side][1] > 0:
					var centre: Vector3 = sides[side][0] / float(sides[side][1])
					spots.append([mesh_instance.global_transform * centre, source.emission])
	return spots


# --- Recolouring --------------------------------------------------------------


## Paints every surface whose imported material is named [param source]
## (e.g. &"void_skin") [param color]. A transparent colour restores the
## imported colour. Covers the model and everything dressed so far (body
## shapes, weapons); call it again after dressing more.
func set_surface_color(source: StringName, color: Color) -> void:
	for i in _materials.size():
		if _material_sources[i] == source:
			_materials[i].set_shader_parameter(
				&"albedo", _imported_albedo[i] if color.a <= 0.0 else color
			)
			# The void skin stays black; the shade tints its rim.
			if _materials[i] in _void_materials:
				_materials[i].set_shader_parameter(
					&"skin_tint", Color(0, 0, 0, 0) if color.a <= 0.0 else color
				)


## Gives the glowing surfaces named [param source] (the eyes) the hue of
## [param color] at their imported brightness, so [member emission_strength]
## still sets how bright they are. A transparent colour restores the
## imported glow.
func set_surface_glow(source: StringName, color: Color) -> void:
	for i in _materials.size():
		if _material_sources[i] != source:
			continue
		var imported := _imported_emission[i]
		var brightness := maxf(imported.r, maxf(imported.g, imported.b))
		_base_emission[i] = (
			imported if color.a <= 0.0 or brightness <= 0.0 else _full_hue(color) * brightness
		)
		_materials[i].set_shader_parameter(&"emission", _base_emission[i] * emission_strength)


## The current albedo of the first surface named [param source], or black.
func get_surface_color(source: StringName) -> Color:
	for i in _materials.size():
		if _material_sources[i] == source:
			return _materials[i].get_shader_parameter(&"albedo")
	return Color.BLACK


## The current glow (before emission_strength) of the first surface named
## [param source], or black.
func get_surface_glow(source: StringName) -> Color:
	for i in _materials.size():
		if _material_sources[i] == source:
			return _base_emission[i]
	return Color.BLACK


## The soft glow's colour now (opaque, brightest channel 1), or black.
func get_glow_color() -> Color:
	return (
		_glow_material.get_shader_parameter(&"glow_color")
		if _glow_material != null
		else Color.BLACK
	)


## [param color] scaled so its brightest channel is 1 (opaque).
static func _full_hue(color: Color) -> Color:
	var top := maxf(maxf(color.r, color.g), maxf(color.b, 0.001))
	return Color(color.r / top, color.g / top, color.b / top)


func _set_shader_param(param: StringName, value: Variant) -> void:
	for material in _materials:
		material.set_shader_parameter(param, value)
