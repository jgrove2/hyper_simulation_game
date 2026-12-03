extends SceneTree
## Builds the combat clips made from Quaternius' Universal Animation Library 2
## (imported by animations/ual2/ual2_standard.glb.import, which saves the raw
## clips as snake_case .res files next to it). Each is one or more pieces of
## raw clips, played one after the other. Re-run after changing CLIPS or
## re-importing the glb:
##   godot --headless --path . -s tools/godot/build_ual2_clips.gd

const DIR := "res://assets/characters/void_creature/animations/ual2/"
const FPS := 30.0
## Clip to write -> its pieces: [raw clip, from, to] (to -1 = its end).
const CLIPS := {
	"sword_light_a": [["sword_regular_a", 0.0, -1.0], ["sword_regular_a_rec", 0.0, -1.0]],
	"sword_light_b": [["sword_regular_b", 0.0, -1.0], ["sword_regular_b_rec", 0.0, -1.0]],
	# From after the spin: the blade drawn back over the shoulder, then down.
	"sword_heavy": [["sword_regular_c", 0.36, 1.6]],
	"hook_punch": [["melee_hook", 0.0, -1.0], ["melee_hook_rec", 0.0, -1.0]],
}
## Clip -> how much of the hips' lean (not their turn) goes to the spine, for
## blows that bend from the hips: actions don't move the hips, and without the
## lean the fist would come up over the head.
const LEAN := {"hook_punch": 1.0}
## Clip -> [how much of the chest's tilt to take out, the side whose arm
## keeps pointing where it did]. The hook is thrown from a deep crouch; on
## straight legs (actions don't move them) its full bend is a bow, so the
## chest comes most of the way up and the fist goes out level from the
## shoulder instead. The other arm (the guard) just rides up with the chest.
const STRAIGHTEN := {"hook_punch": [0.6, "Right"]}
## Clip to write -> the built clip it mirrors left to right (the off hand's
## version of a one-handed blow).
const MIRROR := {"hook_punch_left": "hook_punch"}
## Bones that only move the whole body about (these clips play in place).
const DROP: Array[String] = ["Root"]


func _initialize() -> void:
	var profile := SkeletonProfileHumanoid.new()
	var failed := false
	for clip_name: String in CLIPS:
		var clip := _build(CLIPS[clip_name], profile)
		if clip != null and LEAN.has(clip_name):
			_lean(clip, LEAN[clip_name])
		if clip != null and STRAIGHTEN.has(clip_name):
			_straighten(clip, STRAIGHTEN[clip_name][0], STRAIGHTEN[clip_name][1])
		var path := DIR + clip_name + ".res"
		if clip == null or ResourceSaver.save(clip, path) != OK:
			push_error("build_ual2_clips: could not build " + path)
			failed = true
			continue
		print("%s  %.2f s, %d tracks" % [path, clip.length, clip.get_track_count()])
	for clip_name: String in MIRROR:
		var source := load(DIR + MIRROR[clip_name] + ".res") as Animation
		var path := DIR + clip_name + ".res"
		if source == null or ResourceSaver.save(mirror(source), path) != OK:
			push_error("build_ual2_clips: could not build " + path)
			failed = true
			continue
		print("%s  mirrored from %s" % [path, MIRROR[clip_name]])
	quit(1 if failed else 0)


func _straighten(clip: Animation, amount: float, side: String) -> void:
	var tracks := {}
	for track in clip.get_track_count():
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			tracks[String(clip.track_get_path(track).get_concatenated_subnames())] = track
	for bone in ["Spine", "Chest", "UpperChest", side + "Shoulder", side + "UpperArm"]:
		if not tracks.has(bone):
			push_error("build_ual2_clips: no %s track to straighten" % bone)
			return
	var spine: int = tracks["Spine"]
	for key in clip.track_get_key_count(spine):
		var time := clip.track_get_key_time(spine, key)
		var at := func(bone: String) -> Quaternion:
			return clip.rotation_track_interpolate(tracks[bone], time)
		# The chest's turn in the hips' space (the hips stay upright in actions).
		var chest: Quaternion = at.call("Spine") * at.call("Chest") * at.call("UpperChest")
		var up := chest * Vector3.UP
		var tilt := (
			Quaternion.IDENTITY if up.is_equal_approx(Vector3.UP) else Quaternion(Vector3.UP, up)
		)
		var fix := Quaternion.IDENTITY.slerp(tilt, amount).inverse()
		clip.track_set_key_value(spine, key, fix * at.call("Spine"))
		var shoulder: Quaternion = at.call(side + "Shoulder")
		var arm: int = tracks[side + "UpperArm"]
		var arm_key := clip.track_find_key(arm, time, Animation.FIND_MODE_APPROX)
		if arm_key >= 0:
			# Same turn in the hips' space as before the fix.
			var world: Quaternion = chest * shoulder * at.call(side + "UpperArm")
			clip.track_set_key_value(arm, arm_key, (fix * chest * shoulder).inverse() * world)


## [param clip] mirrored across the body's centre: Left and Right bones swap
## tracks, rotations reflect in the side-to-side axis and positions flip on
## it. Works because the humanoid profile's left and right bones are mirror
## images of each other (rest = M * other side's rest * M, M = flip x).
static func mirror(clip: Animation) -> Animation:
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


func _build(pieces: Array, profile: SkeletonProfile) -> Animation:
	var out := Animation.new()
	var at := 0.0
	for piece: Array in pieces:
		var raw := load(DIR + piece[0] + ".res") as Animation
		if raw == null:
			return null
		var from: float = piece[1]
		var length: float = (raw.length if piece[2] < 0.0 else piece[2]) - from
		for track in raw.get_track_count():
			_track(out, raw.track_get_path(track), raw.track_get_type(track))
		var steps := maxi(roundi(length * FPS), 1)
		# A piece starts on the pose the last one ended on, so skip its first key.
		for step in range(0 if at == 0.0 else 1, steps + 1):
			var t := length * step / steps
			for track in out.get_track_count():
				_copy_key(out, track, at + t, raw, from + t, profile)
		at += length
	out.length = at
	return out


## The track of [param out] for [param path], made if needed (-1 = dropped).
func _track(out: Animation, path: NodePath, type: Animation.TrackType) -> int:
	if (
		type not in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]
		or String(path.get_concatenated_subnames()) in DROP
	):
		return -1
	var track := out.find_track(path, type)
	if track < 0:
		track = out.add_track(type)
		out.track_set_path(track, path)
	return track


func _copy_key(
	out: Animation,
	track: int,
	time: float,
	raw: Animation,
	raw_time: float,
	profile: SkeletonProfile
) -> void:
	var path := out.track_get_path(track)
	var raw_track := raw.find_track(path, out.track_get_type(track))
	if out.track_get_type(track) == Animation.TYPE_POSITION_3D:
		if raw_track >= 0:
			out.position_track_insert_key(
				track, time, raw.position_track_interpolate(raw_track, raw_time)
			)
		return
	var value := Quaternion.IDENTITY
	if raw_track >= 0:
		value = raw.rotation_track_interpolate(raw_track, raw_time)
	else:
		# The import drops tracks that stay at the rest pose.
		var bone := profile.find_bone(path.get_concatenated_subnames())
		if bone >= 0:
			value = profile.get_reference_pose(bone).basis.get_rotation_quaternion()
	out.rotation_track_insert_key(track, time, value)


func _lean(clip: Animation, amount: float) -> void:
	var hips := -1
	var spine := -1
	for track in clip.get_track_count():
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			match String(clip.track_get_path(track).get_concatenated_subnames()):
				"Hips":
					hips = track
				"Spine":
					spine = track
	if hips < 0:
		return
	if spine < 0:
		# The import drops tracks that never leave the rest.
		spine = clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(
			spine, NodePath(String(clip.track_get_path(hips)).replace(":Hips", ":Spine"))
		)
		for key in clip.track_get_key_count(hips):
			clip.rotation_track_insert_key(
				spine, clip.track_get_key_time(hips, key), Quaternion.IDENTITY
			)
	for key in clip.track_get_key_count(spine):
		var q := clip.rotation_track_interpolate(hips, clip.track_get_key_time(spine, key))
		var turn := Quaternion(Vector3.UP, TorsoAimModifier.yaw_of(Basis(q)))
		var lean := Quaternion.IDENTITY.slerp(turn.inverse() * q, amount)
		clip.track_set_key_value(
			spine, key, lean * (clip.track_get_key_value(spine, key) as Quaternion)
		)
