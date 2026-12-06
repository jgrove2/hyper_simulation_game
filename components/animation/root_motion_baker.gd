class_name RootMotionBaker
extends RefCounted
## Bakes root motion into humanoid clips: the ground travel of a clip goes to
## one [constant TRACK] position track that PixelModel's root motion tree
## extracts (AnimationTree.root_motion_track) and RootMotionComponent turns
## into the body's velocity. The bones keep everything else.
##
## Two sources:
##   ROOT_BONE  a mocap clip exported with a root bone (Cascadeur, a CMU or
##              Bandai Namco BVH retargeted with Root mapped in the bone map):
##              the root bone's ground travel becomes the track and the root
##              bone's own track is dropped (the void skeleton has no root
##              bone, the body is the root).
##   HIPS       a clip with no root bone whose hips carry the travel (UAL2,
##              Mixamo without "In Place"): the hips' ground offset from the
##              first frame becomes the track and the hips keep the
##              first frame's ground spot (their height and turn stay).
## Either way the feet land where they did in the clip: what the clip moved
## through the hips (or the root), the body now moves through the world, so
## a planted foot stays planted instead of sliding with the capsule.
##
## Track values stay in the humanoid profile's units (hips height = 1, like
## every retargeted position track); PixelModel scales them by the skeleton's
## motion_scale. Run tools/godot/bake_root_motion.gd to bake clips on disk.

enum Mode { AUTO, ROOT_BONE, HIPS }

const TRACK := ^"RootMotion"
const ROOT_BONE_PATH := ^"%GeneralSkeleton:Root"
const HIPS_PATH := ^"%GeneralSkeleton:Hips"


## Index of [param clip]'s root motion track, or -1.
static func find_root_track(clip: Animation) -> int:
	if clip == null:
		return -1
	return clip.find_track(TRACK, Animation.TYPE_POSITION_3D)


## Root motion of [param clip] between [param from] and [param to] seconds,
## in profile units (zero without a track).
static func displacement(clip: Animation, from: float, to: float) -> Vector3:
	var track := find_root_track(clip)
	if track < 0:
		return Vector3.ZERO
	var a := clip.position_track_interpolate(track, clampf(from, 0.0, clip.length))
	var b := clip.position_track_interpolate(track, clampf(to, 0.0, clip.length))
	return b - a


## A copy of [param clip] with its ground travel moved to [constant TRACK]
## (see the class notes). AUTO uses the root bone when the clip has one,
## otherwise the hips. A clip that already has the track comes back as is.
## Null when the clip has neither source.
static func bake(clip: Animation, mode: Mode = Mode.AUTO) -> Animation:
	if clip == null:
		return null
	if find_root_track(clip) >= 0:
		return clip
	if mode == Mode.AUTO:
		var has_root := clip.find_track(ROOT_BONE_PATH, Animation.TYPE_POSITION_3D) >= 0
		mode = Mode.ROOT_BONE if has_root else Mode.HIPS
	var out := clip.duplicate(true) as Animation
	var source := out.find_track(
		ROOT_BONE_PATH if mode == Mode.ROOT_BONE else HIPS_PATH, Animation.TYPE_POSITION_3D
	)
	if source < 0:
		return null
	var track := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(track, TRACK)
	out.track_set_interpolation_type(track, out.track_get_interpolation_type(source))
	var count := out.track_get_key_count(source)
	if count == 0:
		return null
	var start: Vector3 = out.track_get_key_value(source, 0)
	for key in count:
		var value: Vector3 = out.track_get_key_value(source, key)
		var travel := Vector3(value.x - start.x, 0.0, value.z - start.z)
		out.position_track_insert_key(track, out.track_get_key_time(source, key), travel)
		if mode == Mode.HIPS:
			out.track_set_key_value(source, key, Vector3(start.x, value.y, start.z))
	if mode == Mode.ROOT_BONE:
		# The root bone's turn goes with it: facing is the game's to decide.
		var turn := out.find_track(ROOT_BONE_PATH, Animation.TYPE_ROTATION_3D)
		out.remove_track(source)
		if turn >= 0:
			out.remove_track(turn if turn < source else turn - 1)
	return out


## Largest ground speed (profile units per second) the root track asks for,
## sampled every [param step] seconds. Tools and tests use it to catch a
## bad bake (a jump in the track reads as a huge speed).
static func peak_speed(clip: Animation, step: float = 1.0 / 30.0) -> float:
	var track := find_root_track(clip)
	if track < 0:
		return 0.0
	var peak := 0.0
	var t := 0.0
	while t < clip.length:
		var next := minf(t + step, clip.length)
		var d := displacement(clip, t, next)
		peak = maxf(peak, Vector2(d.x, d.z).length() / maxf(next - t, 0.0001))
		t = next
	return peak
