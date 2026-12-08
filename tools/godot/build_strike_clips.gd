extends SceneTree
## Authors sword and polearm strikes, bare-fisted jabs and hooks, and guards.
## The arm is solved from hand targets and the hooks shift the hips over
## planted feet. Re-run after changing STRIKES:
##   godot --headless --path . -s tools/godot/build_strike_clips.gd
## Append -- polearms to rebuild just the spear and halberd clips.
## Append -- greatsword to rebuild just the two-handed sword clips.

const TwoHandedGrip := preload("res://components/visuals/two_handed_grip_modifier.gd")
const OUT := "res://assets/characters/void_creature/animations/strikes/"
const ANIMS := "res://assets/characters/void_creature/animations/"
const MODEL := "res://assets/characters/void_creature/void_male.glb"
const FPS := 30.0
const LENGTH := 0.72
const HOOK_LENGTH := 1.08
## generic_sword.tres hand_position and hand_rotation_degrees.
const HAND_POSITION := Vector3(0.077, 0.0, -0.031)
const HAND_ROTATION := Vector3(10.0, 0.0, -25.0)

## Polearms: [weapon, ready pose, {clip: [length, keys]}]. A key is
## [time, main palm, shaft, chest turn, elbow, body]. The palm is where the
## right hand closes on the shaft, metres from a point between the shoulders
## (x = the character's left, y = up, z = front), shaft the way the head
## points, chest degrees (+ = to the left), elbow the way the right elbow
## bends out and body (hip yaw degrees + = to the left, hips forward m, hips
## down m). Two-handed weapons put the left hand support_grip_offset further up the
## shaft. Every frame the shaft is pushed clear of the body and the hands are
## pulled within reach (_place_shaft), so a key only needs to be roughly right.
## The legs stay planted and bend under the hips.
const POLEARMS := {
	"spear": ["res://items/weapons/generic_spear.tres",
		# Underarm, the point at the chest of someone in front, the butt out
		# past the hip.
		[0.0, Vector3(-0.24, -0.33, 0.16), Vector3(0.12, 0.20, 1), 0.0, Vector3(-0.2, -1, -0.3), Vector3.ZERO],
		{
			"polearm_ready": [0.72, []],
			"polearm_thrust": [0.76, [
				[0.16, Vector3(-0.27, -0.30, -0.04), Vector3(0.08, 0.14, 1), -26.0, Vector3(-0.5, -0.8, -1), Vector3(-12, -0.02, 0.02)],
				[0.32, Vector3(-0.13, -0.22, 0.42), Vector3(0.08, 0.04, 1), 22.0, Vector3(-0.7, -1, -0.2), Vector3(8, 0.06, 0.03)],
				[0.40, Vector3(-0.13, -0.22, 0.40), Vector3(0.08, 0.05, 1), 20.0, Vector3(-0.7, -1, -0.2), Vector3(8, 0.06, 0.03)],
				[0.55, Vector3(-0.22, -0.29, 0.16), Vector3(0.10, 0.16, 1), -6.0, Vector3(-0.5, -1, -0.5), Vector3(-4, 0.02, 0.02)],
			]],
			"spear_heavy_thrust": [1.04, [
				# Drawn far back by the ribs and held through the charge.
				[0.30, Vector3(-0.29, -0.27, -0.18), Vector3(0.10, 0.10, 1), -40.0, Vector3(-0.4, -0.6, -1), Vector3(-18, -0.04, 0.04)],
				[0.40, Vector3(-0.28, -0.27, -0.14), Vector3(0.09, 0.08, 1), -36.0, Vector3(-0.4, -0.6, -1), Vector3(-16, -0.02, 0.02)],
				# Lunge: hips and chest drive through, the arm all the way out.
				[0.58, Vector3(-0.09, -0.20, 0.50), Vector3(0.06, 0.02, 1), 32.0, Vector3(-0.7, -1, -0.1), Vector3(14, 0.10, 0.05)],
				[0.67, Vector3(-0.09, -0.20, 0.48), Vector3(0.06, 0.03, 1), 28.0, Vector3(-0.7, -1, -0.1), Vector3(12, 0.09, 0.05)],
				[0.81, Vector3(-0.20, -0.27, 0.22), Vector3(0.09, 0.14, 1), 0.0, Vector3(-0.5, -1, -0.5), Vector3(0, 0.04, 0.03)],
			]],
		}],
	"halberd": ["res://items/weapons/generic_halberd.tres",
		# Held across the body: the right hand by the hip near the butt, the
		# left further up in front of the chest, the head up on the left.
		[0.0, Vector3(-0.20, -0.36, 0.18), Vector3(0.55, 0.55, 0.63), 0.0, Vector3(-0.2, -1, -0.3), Vector3.ZERO],
		{
			"halberd_ready": [0.72, []],
			"halberd_thrust": [0.76, [
				# The head comes down level, the shaft drawn back along the right
				# hip, the left shoulder leading.
				[0.16, Vector3(-0.24, -0.34, 0.0), Vector3(0.22, 0.18, 1), -40.0, Vector3(-0.5, -0.6, -1), Vector3(-12, -0.02, 0.02)],
				# Both arms drive the shaft forward, the hips go with it.
				[0.32, Vector3(-0.19, -0.26, 0.13), Vector3(0.06, 0.05, 1), -42.0, Vector3(-0.6, -0.8, -0.6), Vector3(-14, 0.06, 0.03)],
				[0.41, Vector3(-0.19, -0.26, 0.12), Vector3(0.06, 0.06, 1), -42.0, Vector3(-0.6, -0.8, -0.6), Vector3(-14, 0.06, 0.03)],
				[0.55, Vector3(-0.21, -0.34, 0.12), Vector3(0.40, 0.40, 0.82), -15.0, Vector3(-0.3, -1, -0.5), Vector3(-5, 0.02, 0.01)],
			]],
			"halberd_heavy_sweep": [1.16, [
				# Raised over the right shoulder, the axe edge facing forward,
				# the body coiled to the right; held through the charge.
				[0.34, Vector3(-0.12, -0.12, 0.20), Vector3(-0.55, 0.60, -0.58), -45.0, Vector3(-0.8, -0.6, -0.2), Vector3(-18, -0.03, 0.03)],
				[0.46, Vector3(-0.14, -0.20, 0.32), Vector3(-0.75, 0.35, 0.55), -55.0, Vector3(-0.8, -0.8, -0.2), Vector3(-22, 0.0, 0.03)],
				[0.54, Vector3(-0.22, -0.24, 0.32), Vector3(-0.35, 0.20, 0.90), -42.0, Vector3(-0.7, -0.9, -0.3), Vector3(-16, 0.03, 0.04)],
				# The right hand stays by the right hip and the left swings the
				# head across the front, edge first, the hips unwinding into it.
				[0.61, Vector3(-0.18, -0.26, 0.20), Vector3(0.05, 0.05, 1), -30.0, Vector3(-0.6, -1, -0.3), Vector3(-10, 0.06, 0.04)],
				[0.73, Vector3(-0.18, -0.28, 0.18), Vector3(0.80, -0.10, 0.60), 5.0, Vector3(-0.4, -1, -0.2), Vector3(10, 0.06, 0.04)],
				[0.84, Vector3(-0.18, -0.30, 0.16), Vector3(0.85, -0.20, 0.45), 5.0, Vector3(-0.4, -1, -0.2), Vector3(8, 0.04, 0.03)],
			]],
		}],
	"greatsword": ["res://items/weapons/iron_longsword.tres",
		# Both hands in front of the hips, with the left below the right.
		[0.0, Vector3(-0.08, -0.34, 0.31), Vector3(0.30, 0.66, 0.68), 0.0, Vector3(-0.5, -1, 0), Vector3.ZERO],
		{
			"greatsword_ready": [0.8, []],
			"greatsword_cut_right": [0.95, [
				[0.24, Vector3(-0.24, -0.10, 0.24), Vector3(-0.76, 0.48, -0.42), -26.0, Vector3(-0.9, -0.6, -0.1), Vector3(-12, -0.03, 0.02)],
				[0.37, Vector3(-0.21, -0.12, 0.42), Vector3(-0.75, 0.38, 0.54), -19.0, Vector3(-0.8, -0.8, -0.1), Vector3(-8, 0.02, 0.03)],
				[0.47, Vector3(-0.08, -0.24, 0.44), Vector3(0.05, 0.08, 1), 3.0, Vector3(-0.8, -1, 0), Vector3(5, 0.05, 0.04)],
				[0.62, Vector3(0.10, -0.32, 0.33), Vector3(0.82, -0.23, 0.52), 25.0, Vector3(-0.5, -1, 0.1), Vector3(13, 0.04, 0.03)],
			]],
			"greatsword_cut_left": [0.98, [
				[0.22, Vector3(0.12, -0.17, 0.30), Vector3(0.72, 0.49, -0.45), 25.0, Vector3(-0.5, -0.9, 0.2), Vector3(12, -0.02, 0.03)],
				[0.35, Vector3(0.08, -0.19, 0.43), Vector3(0.76, 0.29, 0.58), 19.0, Vector3(-0.7, -0.8, 0.1), Vector3(7, 0.01, 0.03)],
				[0.45, Vector3(-0.06, -0.26, 0.44), Vector3(-0.04, 0.08, 1), -4.0, Vector3(-0.8, -1, 0), Vector3(-4, 0.05, 0.04)],
				[0.61, Vector3(-0.22, -0.33, 0.32), Vector3(-0.84, -0.24, 0.49), -25.0, Vector3(-0.8, -1, -0.2), Vector3(-14, 0.04, 0.03)],
			]],
			"greatsword_overhead": [1.24, [
				[0.37, Vector3(-0.19, 0.22, 0.24), Vector3(-0.17, 0.84, -0.52), -14.0, Vector3(-0.9, -0.5, -0.3), Vector3(-8, -0.02, 0.025)],
				[0.53, Vector3(-0.15, 0.18, 0.33), Vector3(-0.13, 0.97, 0.24), -10.0, Vector3(-0.85, -0.6, -0.1), Vector3(-5, 0.01, 0.02)],
				[0.65, Vector3(-0.08, -0.13, 0.45), Vector3(0.04, 0.02, 1), 5.0, Vector3(-0.8, -1, 0), Vector3(4, 0.07, 0.06)],
				[0.82, Vector3(-0.04, -0.41, 0.38), Vector3(0.09, -0.55, 0.83), 11.0, Vector3(-0.7, -1, 0.1), Vector3(7, 0.05, 0.07)],
			]],
		}],
}
## Body volumes the shaft keeps out of: [from bone, to bone, radius m, offset
## of both ends in the character's axes]. The torso is a little deeper in
## front of the spine than behind it.
const BODY := [
	["Hips", "Neck", 0.15, Vector3(0, -0.06, 0.02)],
	["Neck", "Head", 0.12, Vector3(0, 0.0, 0.03)],
	["RightUpperLeg", "RightLowerLeg", 0.085, Vector3.ZERO],
	["LeftUpperLeg", "LeftLowerLeg", 0.085, Vector3.ZERO],
]
const SHAFT_RADIUS := 0.02
## Shoulder to wrist with the arm nearly straight: the SupportGrip lets the
## left arm reach 96% of its length (0.43 m) before it pulls the weapon in.
const WRIST_REACH := 0.42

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
	# Bare-handed parry: both fists up by the chin, elbows in.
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
	var args := OS.get_cmdline_user_args()
	if "polearms" in args or "greatsword" in args:
		var families: Array[String] = []
		families.assign(["greatsword"] if "greatsword" in args else ["spear", "halberd"])
		var polearms_built := _build_polearms(model, families)
		model.free()
		quit(0 if polearms_built else 1)
		return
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
	if not _build_polearms(model):
		failed = true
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


# --- Polearms ---------------------------------------------------------------

## The polearm being built: right and left hand mounts (grip frame in the hand
## bone's space), how far the butt and tip are from the right palm along the
## shaft, and the gap between the hands (0 = one hand).
var _right_mount := Transform3D.IDENTITY
var _left_mount := Transform3D.IDENTITY
var _butt := 0.0
var _tip := 0.0
var _spacing := 0.0
## The last frame's move off the keyed palm, eased out frame by frame so the
## shaft keeps clear on the side it is on instead of jumping to the other.
var _correction := Vector3.ZERO


func _build_polearms(model: Node3D, families: Array[String] = ["spear", "halberd", "greatsword"]) -> bool:
	for weapon in families:
		var spec: Array = POLEARMS[weapon]
		_read_polearm(model, load(spec[0]) as WeaponData)
		var strikes: Dictionary = spec[2]
		for strike: String in strikes:
			var clip := _build_polearm(spec[1], strikes[strike][1], strikes[strike][0])
			# The final pose matches ready. CombatAnimator ends attacks at their
			# configured end time. Looping prevents the one-shot from fading early
			# when the timing warper briefly speeds up a thrust.
			clip.loop_mode = Animation.LOOP_LINEAR
			var path: String = OUT + strike + ".res"
			if ResourceSaver.save(clip, path) != OK:
				push_error("build_strike_clips: could not write " + path)
				return false
			print("built " + path)
	return true


## Hand mounts and shaft extent of [param data], as WeaponVisualComponent and
## its SupportGrip place them.
func _read_polearm(model: Node3D, data: WeaponData) -> void:
	var right := _bone("RightHand")
	var left := _bone("LeftHand")
	_right_mount = BoneFrames.bone_offset(
		model, _skeleton, right,
		BoneFrames.hand_target(model, _skeleton, right, data.hand_position, data.hand_rotation_degrees)
	).orthonormalized()
	_left_mount = BoneFrames.bone_offset(
		model, _skeleton, left,
		BoneFrames.hand_target(model, _skeleton, left, WeaponVisualComponent.SUPPORT_PALM, Vector3.ZERO)
	)
	_spacing = data.support_grip_offset if data.two_handed else 0.0
	var weapon := data.model_scene.instantiate() as Node3D
	var extent := WeaponVisualComponent.mesh_extent(weapon)
	weapon.free()
	_butt = extent.position.y - data.grip_offset
	_tip = extent.end.y - data.grip_offset


func _build_polearm(guard: Array, keys: Array, length: float) -> Animation:
	_pose_guard()
	var centre := _chest_centre()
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
	var worst := 0.0
	var worst_time := 0.0
	_correction = Vector3.ZERO
	var steps := roundi(length * FPS)
	for step in steps + 1:
		var time := length * step / steps
		_pose_guard()
		var key := _sample(all, time)
		_pose_polearm_body(key[5], key[3])
		var shaft := (key[2] as Vector3).normalized()
		var keyed := centre + (key[1] as Vector3)
		var palm := _place_shaft(keyed + _correction * 0.75, shaft)
		_correction = palm - keyed
		_pose_polearm_arms(palm, shaft, key[4])
		var depth := _shaft_depth(palm, shaft)
		if depth > worst:
			worst = depth
			worst_time = time
		for bone: String in tracks:
			out.rotation_track_insert_key(tracks[bone], time, _skeleton.get_bone_pose_rotation(_bone(bone)))
		out.position_track_insert_key(hips, time, _skeleton.get_bone_pose_position(_bone("Hips")))
	if worst > 0.005:
		push_warning("build_strike_clips: shaft %.3f m inside the body at %.2f s" % [worst, worst_time])
	return out


## Moves the hips (yaw, forward, down) over the planted feet, then turns the
## chest the rest of the way to [param chest] degrees and leans it into the
## step. The head keeps looking ahead.
func _pose_polearm_body(body: Vector3, chest: float) -> void:
	var feet := [_global(_bone("LeftFoot")), _global(_bone("RightFoot"))]
	_skeleton.set_bone_pose_position(_bone("Hips"), _hips + Vector3(0.0, -body.z, body.y))
	_turn_bone("Hips", Quaternion(Vector3.UP, deg_to_rad(body.x)))
	var sides := ["Left", "Right"]
	for i in sides.size():
		var side: String = sides[i]
		var thigh := side + "UpperLeg"
		var shin := side + "LowerLeg"
		var foot := side + "Foot"
		var planted: Transform3D = feet[i]
		# Knees bend forward and a little out.
		var bend := Vector3(0.25 if side == "Left" else -0.25, 0.0, 1.0)
		_solve_limb(thigh, shin, foot, planted.origin, bend)
		var rotation := _global(_bone(foot)).basis.get_rotation_quaternion()
		_turn_bone(foot, planted.basis.get_rotation_quaternion() * rotation.inverse())
	var twist := Quaternion(Vector3.UP, deg_to_rad(chest - body.x) / 3.0)
	var lean := Quaternion(Vector3.RIGHT, body.y * 1.2 / 3.0)
	for bone: String in ["Spine", "Chest", "UpperChest"]:
		_turn_bone(bone, twist * lean)
	var look := Quaternion(Vector3.UP, -deg_to_rad(chest) / 2.0)
	_turn_bone("Neck", look)
	_turn_bone("Head", look * Quaternion(Vector3.RIGHT, -body.y * 1.2))


## Where the right palm goes so the shaft through it along [param shaft]
## stays out of the body and both wrists are within WRIST_REACH of their
## shoulders (beyond it the SupportGrip pulls the weapon in at runtime).
func _place_shaft(palm: Vector3, shaft: Vector3) -> Vector3:
	for i in 8:
		var grips := _wrists(palm, shaft)
		palm += _within_reach(grips[0], "RightUpperArm") - grips[0]
		if not is_zero_approx(_spacing):
			grips = _wrists(palm, shaft)
			palm += _within_reach(grips[1], "LeftUpperArm") - grips[1]
		palm += _shaft_push(palm, shaft)
	return palm


## How far to move the shaft to clear the BODY volumes.
func _shaft_push(palm: Vector3, shaft: Vector3) -> Vector3:
	var push := Vector3.ZERO
	var butt := palm + shaft * _butt
	var tip := palm + shaft * _tip
	for volume: Array in BODY:
		var a := _origin(volume[0]) + (volume[3] as Vector3)
		var b := _origin(volume[1]) + (volume[3] as Vector3)
		var closest := Geometry3D.get_closest_points_between_segments(butt, tip, a, b)
		var gap: Vector3 = closest[0] - closest[1]
		var need: float = volume[2] + SHAFT_RADIUS + 0.01 - gap.length()
		if need > 0.0:
			# Straight through the middle: out to the right.
			var away := gap.normalized() if gap.length() > 0.001 else Vector3.LEFT
			push += away * need
	return push


## How deep the shaft is in the body (0 = clear).
func _shaft_depth(palm: Vector3, shaft: Vector3) -> float:
	var deepest := 0.0
	for volume: Array in BODY:
		var a := _origin(volume[0]) + (volume[3] as Vector3)
		var b := _origin(volume[1]) + (volume[3] as Vector3)
		var closest := Geometry3D.get_closest_points_between_segments(
			palm + shaft * _butt, palm + shaft * _tip, a, b
		)
		deepest = maxf(deepest, volume[2] + SHAFT_RADIUS - (closest[0] - closest[1]).length())
	return deepest


func _within_reach(point: Vector3, shoulder: String) -> Vector3:
	var joint := _origin(shoulder)
	return joint + (point - joint).limit_length(WRIST_REACH)


## The weapon's axes for a shaft along [param shaft]: +X (the halberd's
## cutting edge) level.
func _weapon_basis(shaft: Vector3) -> Basis:
	# A sword passes through vertical during overhead cuts. Project a fixed
	# lateral axis to keep the edge from flipping when the tip goes past vertical.
	var edge := Vector3.RIGHT.slide(shaft) if _spacing < 0.0 else Vector3.UP.cross(shaft)
	edge = edge.normalized() if edge.length() > 0.1 else Vector3.RIGHT
	return Basis(edge, shaft, edge.cross(shaft)).orthonormalized()


## Right and left hand poses with the right palm at [param palm]: the left
## support_grip_offset up the shaft, or slid down it until the arm reaches.
func _hands(palm: Vector3, shaft: Vector3) -> Array[Transform3D]:
	var weapon := _weapon_basis(shaft)
	var right := Transform3D(weapon, palm) * _right_mount.affine_inverse()
	var grip := Transform3D(weapon, palm) * Transform3D(Basis(Vector3.UP, PI), Vector3.UP * _spacing)
	var left := grip * _left_mount.affine_inverse()
	if _spacing > 0.0:
		# The left hand slides down the shaft as far as the SupportGrip lets it.
		left.origin -= weapon.y * TwoHandedGrip.slide_to_reach(
			left.origin, weapon.y, _origin("LeftUpperArm"), WRIST_REACH,
			maxf(_spacing - TwoHandedGrip.MIN_HAND_GAP, 0.0)
		)
	return [right, left]


func _wrists(palm: Vector3, shaft: Vector3) -> Array[Vector3]:
	var hands := _hands(palm, shaft)
	return [hands[0].origin, hands[1].origin]


## Puts the right palm on the shaft at [param palm] and the left hand
## support_grip_offset further up, as the SupportGrip will at runtime.
func _pose_polearm_arms(palm: Vector3, shaft: Vector3, elbow: Vector3) -> void:
	var hands := _hands(palm, shaft)
	_solve_limb("RightUpperArm", "RightLowerArm", "RightHand", hands[0].origin, elbow)
	_set_global_rotation("RightHand", hands[0].basis)
	if is_zero_approx(_spacing):
		return
	_solve_limb("LeftUpperArm", "LeftLowerArm", "LeftHand", hands[1].origin, Vector3(0.6, -1.0, -0.2))
	_set_global_rotation("LeftHand", hands[1].basis)


func _set_global_rotation(bone: String, target: Basis) -> void:
	var now := _global(_bone(bone)).basis.get_rotation_quaternion()
	_turn_bone(bone, target.get_rotation_quaternion() * now.inverse())
