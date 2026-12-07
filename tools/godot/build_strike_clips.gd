extends SceneTree
## Authors sword strikes, bare-fisted jabs and hooks, and the fists guard.
## The arm is solved from hand targets and the hooks shift the hips over
## planted feet. Re-run after changing STRIKES:
##   godot --headless --path . -s tools/godot/build_strike_clips.gd

const OUT := "res://assets/characters/void_creature/animations/strikes/"
const ANIMS := "res://assets/characters/void_creature/animations/"
const MODEL := "res://assets/characters/void_creature/void_male.glb"
const FPS := 30.0
const LENGTH := 0.72
const HOOK_LENGTH := 1.08
## generic_sword.tres hand_position and hand_rotation_degrees.
const HAND_POSITION := Vector3(0.077, 0.0, -0.031)
const HAND_ROTATION := Vector3(10.0, 0.0, -25.0)

## Key moments: [time, hand, blade, chest turn, elbow]. The hand is metres
## from a point between the shoulders (x = the character's left, y = up,
## z = front), blade the way it points, chest degrees (+ = to the left) and
## elbow the way the elbow bends out. Start and end are the armed guard.
## Hook keys also carry hip yaw, sideways shift, and vertical shift.
const STRIKES := {
	"swipe_left_to_right":
	[
		# Cocked across the body at the left shoulder.
		[0.15, Vector3(0.16, 0.02, 0.22), Vector3(0.75, 0.45, -0.5), 35.0, Vector3(-0.3, -1, 0.1)],
		[0.28, Vector3(-0.08, -0.08, 0.50), Vector3(0.1, 0.0, 1.0), 0.0, Vector3(-0.6, -1, 0)],
		# Out wide on the right.
		[0.42, Vector3(-0.58, -0.08, 0.18), Vector3(-1.0, 0.0, 0.0), -38.0, Vector3(-0.2, -1, -0.4)],
	],
	"swipe_right_to_left":
	[
		# Wound back out on the right.
		[0.15, Vector3(-0.52, 0.06, -0.04), Vector3(-0.7, 0.4, -0.6), -38.0, Vector3(-0.4, -0.8, -0.5)],
		[0.28, Vector3(-0.14, -0.08, 0.50), Vector3(0.0, 0.0, 1.0), 0.0, Vector3(-0.8, -0.8, 0)],
		# Through to the left hip.
		[0.42, Vector3(0.20, -0.18, 0.30), Vector3(0.95, -0.15, 0.1), 38.0, Vector3(-0.5, -1, 0.2)],
	],
	"thrust":
	[
		# Drawn back by the ribs, point forward.
		[0.17, Vector3(-0.26, -0.28, -0.02), Vector3(0.05, 0.05, 1.0), -32.0, Vector3(-0.5, -0.2, -1)],
		[0.28, Vector3(-0.08, -0.07, 0.58), Vector3(0.0, 0.0, 1.0), 18.0, Vector3(-0.7, -1, 0)],
		[0.40, Vector3(-0.08, -0.07, 0.57), Vector3(0.0, 0.0, 1.0), 18.0, Vector3(-0.7, -1, 0)],
	],
	# Bare fists: a straight punch from the chin, the arm along the line of
	# sight, the chest turning into it; the left one is this mirrored (MIRROR).
	"jab_right":
	[
		# Fist up by the chin, elbow tucked.
		[0.14, Vector3(-0.13, 0.07, 0.20), Vector3(0.0, 1.0, 0.25), -12.0, Vector3(-0.2, -1, 0)],
		[0.30, Vector3(-0.05, 0.03, 0.62), Vector3(0.0, 1.0, 0.0), 14.0, Vector3(-0.4, -1, 0)],
		[0.40, Vector3(-0.05, 0.03, 0.61), Vector3(0.0, 1.0, 0.0), 14.0, Vector3(-0.4, -1, 0)],
		[0.56, Vector3(-0.13, 0.07, 0.20), Vector3(0.0, 1.0, 0.25), -6.0, Vector3(-0.2, -1, 0)],
	],
	# The guard: both fists up by the chin, elbows in (held; the idle and the
	# combat stance of bare hands).
	"fists_guard":
	[
		[0.14, Vector3(-0.13, 0.07, 0.20), Vector3(0.0, 1.0, 0.25), -12.0, Vector3(-0.2, -1, 0)],
	],
	# Load the striking side, turn through contact, then unwind into guard.
	"hook_right":
	[
		[0.10, Vector3(-0.13, 0.07, 0.20), Vector3(0, 1, 0.25), -12.0, Vector3(-0.2, -1, 0), Vector3.ZERO],
		[0.24, Vector3(-0.37, 0.02, 0.07), Vector3.UP, -29.0, Vector3(-1, -0.45, -0.3), Vector3(-15, -0.05, -0.045)],
		[0.36, Vector3(-0.31, 0.04, 0.32), Vector3.UP, -5.0, Vector3(-1, -0.25, 0), Vector3(4, -0.015, -0.040)],
		[0.44, Vector3(0.03, 0.02, 0.39), Vector3.UP, 22.0, Vector3(-1, -0.15, 0.2), Vector3(18, 0.045, -0.030)],
		[0.58, Vector3(0.20, -0.04, 0.27), Vector3(0.05, 1, 0.15), 34.0, Vector3(-0.9, -0.4, 0.1), Vector3(23, 0.070, -0.045)],
		[0.69, Vector3(0.14, -0.06, 0.22), Vector3(0.05, 1, 0.20), 27.0, Vector3(-0.8, -0.55, 0.15), Vector3(17, 0.055, -0.040)],
		[0.91, Vector3(-0.13, 0.07, 0.20), Vector3(0, 1, 0.25), -12.0, Vector3(-0.2, -1, 0), Vector3.ZERO],
	],
}
## Clip to write -> the built strike it mirrors left to right.
const MIRROR := {"jab_left": "jab_right", "hook_left": "hook_right"}
## Bare-fisted strikes: they start and end on their first key (fist at the
## chin, not the sword idle's hanging arm), and the other fist stays up at
## the chin (OFF_FIST) instead of hanging.
const FIST_STRIKES: Array[String] = ["jab_right", "fists_guard", "hook_right"]
## Clips that loop (a held pose).
const LOOPS: Array[String] = ["fists_guard"]
## Where the idle fist sits: [hand, elbow], as in STRIKES (left side).
const OFF_FIST := [Vector3(0.11, 0.06, 0.20), Vector3(0.2, -1, 0)]

var _skeleton: Skeleton3D
## Bone name -> its rotation in the guard pose.
var _guard := {}
var _hips := Vector3.ZERO
## The blade's direction in the right hand bone's space.
var _blade_local := Vector3.UP


func _initialize() -> void:
	var model := (load(MODEL) as PackedScene).instantiate() as Node3D
	_skeleton = BoneFrames.find_skeleton(model)
	var hand := _bone("RightHand")
	var held := BoneFrames.hand_target(model, _skeleton, hand, HAND_POSITION, HAND_ROTATION)
	_blade_local = BoneFrames.bone_offset(model, _skeleton, hand, held).basis.y.normalized()
	_read_guard()
	DirAccess.make_dir_recursive_absolute(OUT)
	var baked: Dictionary[String, Animation] = {}
	var failed := false
	for strike: String in STRIKES:
		var path := OUT + strike + ".res"
		var length := HOOK_LENGTH if strike == "hook_right" else LENGTH
		var clip := _build(STRIKES[strike], strike in FIST_STRIKES, length)
		if strike in LOOPS:
			clip.loop_mode = Animation.LOOP_LINEAR
		if ResourceSaver.save(clip, path) != OK:
			push_error("build_strike_clips: could not write " + path)
			failed = true
			continue
		baked[strike] = clip
		print("built " + path)
	for strike: String in MIRROR:
		var source := baked.get(MIRROR[strike]) as Animation
		var path := OUT + strike + ".res"
		if source == null or ResourceSaver.save(PixelModel.mirror_clip(source), path) != OK:
			push_error("build_strike_clips: could not write " + path)
			failed = true
			continue
		print("built " + path + " (mirrored)")
	model.free()
	quit(1 if failed else 0)


## The armed guard: the legs and hips of the idle, the body above of the
## sword idle.
func _read_guard() -> void:
	var idle := load(ANIMS + "idle.res") as Animation
	var armed := load(ANIMS + "sword_idle.res") as Animation
	for clip: Animation in [armed, idle]:
		for track in clip.get_track_count():
			var bone := String(clip.track_get_path(track).get_concatenated_subnames())
			# The off arm hangs as in the idle.
			var legs := (
				bone == "Hips"
				or bone.begins_with("Left")
				or bone.contains("Leg")
				or bone.ends_with("Foot")
				or bone.ends_with("Toes")
			)
			if (clip == idle) != legs:
				continue
			if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
				_guard[bone] = clip.rotation_track_interpolate(track, 0.0)
			elif bone == "Hips":
				_hips = clip.position_track_interpolate(track, 0.0)
				_hips.x = 0.0
				_hips.z = 0.0


func _build(keys: Array, fists: bool, length: float) -> Animation:
	_pose_guard()
	var centre := _chest_centre()
	var hand := _bone("RightHand")
	var elbow := _origin("RightLowerArm") - _origin("RightUpperArm")
	var guard := [
		0.0,
		_origin("RightHand") - centre,
		_global(hand).basis.orthonormalized() * _blade_local,
		0.0,
		elbow.normalized(),
	]
	if fists:
		guard = (keys[0] as Array).duplicate()
		guard[0] = 0.0
	var all: Array = [guard]
	all.append_array(keys)
	var last := guard.duplicate()
	last[0] = length
	all.append(last)

	var out := Animation.new()
	out.length = length
	var tracks := {}
	for bone: String in _guard:
		var track := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(track, NodePath("%GeneralSkeleton:" + bone))
		tracks[bone] = track
	var hips := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(hips, NodePath("%GeneralSkeleton:Hips"))

	var steps := roundi(length * FPS)
	for step in steps + 1:
		var time := length * step / steps
		_pose_guard()
		var pose := _sample(all, time)
		if pose.size() > 5:
			_shift_hook_weight(pose[5])
		_pose_arm(pose, centre)
		if fists:
			_pose_off_fist(centre)
		for bone: String in tracks:
			out.rotation_track_insert_key(tracks[bone], time, _skeleton.get_bone_pose_rotation(_bone(bone)))
		out.position_track_insert_key(hips, time, _skeleton.get_bone_pose_position(_bone("Hips")))
	return out


## The key moment at [param time]: a spline through the keys, so the hand
## travels in arcs and doesn't stop at each of them.
func _sample(keys: Array, time: float) -> Array:
	var i := 0
	while i < keys.size() - 2 and time > keys[i + 1][0]:
		i += 1
	var a: Array = keys[maxi(i - 1, 0)]
	var b: Array = keys[i]
	var c: Array = keys[i + 1]
	var d: Array = keys[mini(i + 2, keys.size() - 1)]
	var t := clampf(inverse_lerp(b[0], c[0], time), 0.0, 1.0)
	# Ease out of the guard and back into it.
	if i == 0:
		t = t * t * (2.0 - t)
	elif i == keys.size() - 2:
		t = smoothstep(0.0, 1.0, t)
	var out := [time]
	var hand: Vector3 = b[1]
	out.append(hand.cubic_interpolate(c[1], a[1], d[1], t))
	out.append((b[2] as Vector3).normalized().slerp((c[2] as Vector3).normalized(), t))
	out.append(lerpf(b[3], c[3], t))
	out.append((b[4] as Vector3).lerp(c[4], t).normalized())
	if b.size() > 5:
		out.append((b[5] as Vector3).lerp(c[5], t))
	return out


## Turns the chest, then puts the right hand and the blade where
## [param key] says.
func _pose_arm(key: Array, centre: Vector3) -> void:
	var turn := deg_to_rad(key[3])
	for bone: String in ["Spine", "Chest", "UpperChest"]:
		_turn_bone(bone, Quaternion(Vector3.UP, turn / 3.0))
	# The head keeps looking ahead.
	var hip_turn := deg_to_rad((key[5] as Vector3).x) if key.size() > 5 else 0.0
	var look := Quaternion(Vector3.UP, -turn * 0.4 - hip_turn * 0.5)
	_turn_bone("Neck", look)
	_turn_bone("Head", look)

	_solve_limb("RightUpperArm", "RightLowerArm", "RightHand", centre + (key[1] as Vector3), key[4])
	var hand := _bone("RightHand")
	var blade := _global(hand).basis.orthonormalized() * _blade_local
	_turn_bone("RightHand", Quaternion(blade.normalized(), (key[2] as Vector3).normalized()))


## The left fist up at the chin (OFF_FIST), the arm solved to reach it.
func _pose_off_fist(centre: Vector3) -> void:
	_solve_limb(
		"LeftUpperArm", "LeftLowerArm", "LeftHand", centre + (OFF_FIST[0] as Vector3), OFF_FIST[1]
	)


## Shift over the planted feet and keep both soles on their guard pose.
func _shift_hook_weight(shift: Vector3) -> void:
	if shift.is_zero_approx():
		return
	var feet := [_global(_bone("LeftFoot")), _global(_bone("RightFoot"))]
	_skeleton.set_bone_pose_position(_bone("Hips"), _hips + Vector3(shift.y, shift.z, 0.0))
	_turn_bone("Hips", Quaternion(Vector3.UP, deg_to_rad(shift.x)))
	var sides := ["Left", "Right"]
	for i in sides.size():
		var side: String = sides[i]
		var thigh := side + "UpperLeg"
		var shin := side + "LowerLeg"
		var foot := side + "Foot"
		var planted: Transform3D = feet[i]
		_solve_limb(thigh, shin, foot, planted.origin, _origin(shin) - _origin(thigh))
		var rotation := _global(_bone(foot)).basis.get_rotation_quaternion()
		_turn_bone(foot, planted.basis.get_rotation_quaternion() * rotation.inverse())


## Place the end of a limb as close to the target as its length allows.
func _solve_limb(
	upper_bone: String, lower_bone: String, end_bone: String, target: Vector3, bend: Vector3
) -> void:
	var joint := _origin(upper_bone)
	var upper := joint.distance_to(_origin(lower_bone))
	var lower := _origin(lower_bone).distance_to(_origin(end_bone))
	var reach := target - joint
	var distance := clampf(reach.length(), absf(upper - lower) + 0.01, (upper + lower) * 0.995)
	var along := reach.normalized()
	var pole := (bend - along * bend.dot(along)).normalized()
	var angle := acos(clampf((upper * upper + distance * distance - lower * lower) / (2.0 * upper * distance), -1.0, 1.0))
	_aim(upper_bone, lower_bone, joint + (along * cos(angle) + pole * sin(angle)) * upper)
	_aim(lower_bone, end_bone, joint + along * distance)


## Turns [param bone] so that [param child] points at [param target].
func _aim(bone: String, child: String, target: Vector3) -> void:
	var from := (_origin(child) - _origin(bone)).normalized()
	var to := (target - _origin(bone)).normalized()
	_turn_bone(bone, Quaternion(from, to))


## Turns [param bone] by [param turn], given in the skeleton's space.
func _turn_bone(bone: String, turn: Quaternion) -> void:
	var index := _bone(bone)
	var parent := _skeleton.get_bone_parent(index)
	var above := Quaternion.IDENTITY
	if parent >= 0:
		above = _global(parent).basis.get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(
		index, above.inverse() * turn * above * _skeleton.get_bone_pose_rotation(index)
	)


## The posed bone in skeleton space. (Out of the tree the skeleton's own
## global poses don't follow set_bone_pose_*.)
func _global(bone: int) -> Transform3D:
	var out := _skeleton.get_bone_pose(bone)
	var parent := _skeleton.get_bone_parent(bone)
	while parent >= 0:
		out = _skeleton.get_bone_pose(parent) * out
		parent = _skeleton.get_bone_parent(parent)
	return out


func _pose_guard() -> void:
	_skeleton.reset_bone_poses()
	for bone: String in _guard:
		if _skeleton.find_bone(bone) >= 0:
			_skeleton.set_bone_pose_rotation(_bone(bone), _guard[bone])
	_skeleton.set_bone_pose_position(_bone("Hips"), _hips)


func _chest_centre() -> Vector3:
	return (_origin("LeftUpperArm") + _origin("RightUpperArm")) / 2.0


func _origin(bone: String) -> Vector3:
	return _global(_bone(bone)).origin


func _bone(bone: String) -> int:
	return _skeleton.find_bone(bone)
