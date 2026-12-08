extends SceneTree
## Builds the combat clips taken from Epic's Paragon animations (the Fab pack
## "Paragon animations retargeted to Manny", UE5 Manny skeleton). The pack is
## Epic content under the Unreal Engine EULA and is not in the repo: only the
## clips this script writes to animations/paragon/ are (see license.txt there).
##
## Setup, once per machine (the source folder is gitignored):
##   1. Copy each FBX named in CLIPS from the pack
##      (<pack>/ParagonAnimationsRetargetedToManny/<Hero>Manny/...) to
##      animations/paragon/source/<name>.fbx AND animations/paragon/source/raw/<name>.fbx.
##   2. Import once (godot --headless --path . --import), then in every
##      source/<name>.fbx.import set animation/trimming=false and, under
##      _subresources, the Skeleton3D node's retarget/bone_map to
##      assets/characters/shared/manny_bone_map.tres with
##      retarget/remove_tracks/unmapped_bones=true; in every
##      source/raw/<name>.fbx.import set animation/trimming=false and
##      animation/remove_immutable_tracks=false (no bone map). Import again.
##   3. godot --headless --path . -s tools/godot/build_paragon_clips.gd
##
## Why two copies: Manny's torso has five spine bones and two neck bones, the
## humanoid profile three and one. Godot's retarget keeps the mapped bones
## (spine_01, spine_03, spine_05) and leaves spine_02 and spine_04 at rest,
## which loses a third of every twist and bend of the torso (10-20 degrees in
## these swings). The raw copy holds the whole chain: each mapped bone's
## global turn is taken from it and carried into the retargeted clip's axes
##   G_new = G_raw_full * G_raw_rest_between^-1 * G_retargeted
## (G_raw_rest_between: the raw pose with every unmapped bone at rest, which
## is what Godot retargeted), then made local again along the profile chain.

const SRC := "res://assets/characters/void_creature/animations/paragon/source/"
const DIR := "res://assets/characters/void_creature/animations/paragon/"
const BONE_MAP := "res://assets/characters/shared/manny_bone_map.tres"
const FPS := 30.0
## Clip to write -> its pieces: [source, from, to] (to -1 = its end), played
## one after the other. Source names are the staged copies (the pack path
## after each).
const CLIPS := {
	# Kwang's two-handed sword blows, reused with the warhammer.
	"warhammer_kwang_a": [["kwang_attack_a", 0.0, -1.0]],
	"warhammer_kwang_b": [["kwang_attack_b", 0.0, -1.0]],
	"warhammer_kwang_c": [["kwang_attack_c", 0.0, -1.0]],
	"warhammer_kwang_d": [["kwang_attack_d", 0.0, -1.0]],
	"warhammer_idle": [["kwang_idle", 0.0, -1.0]],
	# Sword light combo (Terra, sword and shield): three swings from guard,
	# cut before the long held follow-through (the fade-out returns to guard).
	# terramanny/Attack/Primary_Melee_A_slow, _B_slow, _C_slow
	"sword_swing_a": [["terra_melee_a", 0.0, 1.1]],
	"sword_swing_b": [["terra_melee_b", 0.0, 1.0]],
	"sword_swing_c": [["terra_melee_c", 0.0, 1.0]],
	# Heavy with a shield on the arm (Terra): sword raised high, shield tucked
	# in, a diagonal cut. ShieldData.heavy_attack plays it instead of the
	# weapon's own heavy. terramanny/Attack/Primary_Melee_D_slow
	"sword_shield_heavy": [["terra_melee_d", 0.0, 1.0]],
	# Sword heavy (Yin): blade raised over the head, then a diagonal cut.
	# YinManny/Primary_Attack_D_Slow, cut before the long hold.
	"sword_overhead": [["yin_attack_d_slow", 0.0, 0.8]],
	# Shield guard (Murdock): upright, shield up in front, head beside it.
	# MurdockManny/Shield_Loop
	"shield_guard": [["murdock_shield_loop", 0.0, -1.0]],
	# A blocked hit (Murdock): the shield arm jolts, the body stays upright.
	# MurdockManny/hitreact/Shield_HitReact_A
	"shield_impact": [["murdock_shield_hit_a", 0.0, -1.0]],
	# Dual wielding, main-hand weapon plus an off-hand dagger (Countess, two
	# blades): a backhand cut with both, a rising cut, and a lunging cross cut
	# for the heavy. A lone dagger plays the sword's swings instead: these
	# swing the off hand too.
	# CountessManny/Primary_Attack_A_Normal, Primary_Attack_Normal, Primary_Attack_B_Normal
	"dual_slash": [["countess_attack_a", 0.0, 0.7]],
	"dual_rising": [["countess_attack_n", 0.0, 0.7]],
	"dual_cross": [["countess_attack_b", 0.0, -1.0]],
	# Unarmed: Crunch's right hook (mirrored for the left), and Steel's
	# shield bash as the heavy punch.
	# CrunchManny/Ability/Ability_Hook; steelmanny/Attack/Steel_Attack_Melee_A_Normal_V1
	"fist_hook": [["crunch_hook", 0.1, 0.9]],
	"fist_bash": [["steel_melee_a", 0.0, -1.0]],
	# Stun (Kallari): a dazed, swaying stoop. KallariManny/Stun_Idle
	"stun_wobble": [["kallari_stun_idle", 0.0, -1.0]],
	# One-handed heavy (Kwang): the blade rises from low in front to behind
	# the head (the end of his second swing, played by the charge and held
	# there), then a full overhead chop into a lunge.
	# KwangManny/Attack/PrimaryAttack_B_Slow 0.2-0.6, PrimaryAttack_C_Slow
	"sword_heavy_chop": [["kwang_attack_b", 0.2, 0.6], ["kwang_attack_c", 0.0, 1.0]],
	# Shield block (Greystone's deflect): the most braced frame held as a
	# static loop, legs wide and bent, the shield forearm locked in front.
	# GreystoneManny/Deflect_InPlace @ 0.3 s. See HOLD.
	"shield_brace": [["greystone_deflect", 0.3, 0.3]],
	# Recoil from the held brace and settle back into that same pose.
	"shield_brace_impact": [["greystone_deflect", 0.3, 0.19], ["greystone_deflect", 0.19, 0.3]],
	# Unarmed: the generic Mixamo idle and jogs (animations/idle.res, jog_*.res);
	# the guard, jabs and hooks are hand built (build_strike_clips.gd). Paragon
	# idles and jogs for bare hands were tried and cut (Crunch's hold the arms
	# back at the chest line; Kwang's and Aurora's were not wanted). Crunch clips: straight jab and cross (the heavy is the
	# hook below; Crunch's uppercut leaps off the ground and was cut); the guard hold and the fast swat that starts the parry.
	# CrunchManny/Jog/Jog_{Fwd,Bwd,Left,Right}, Idle_TravelMode, Idle_Combat,
	# Ability/Ability_Combo_01_Fast, _02_Fast,
	# Ability/Ability_DashingCross_Start
	# Sword in hand: Aurora's forward and lateral jogs carry the blade low.
	# KwangManny/Jog/Jog_Bwd takes quicker steps with less knee dip.
	"armed_jog_forward": [["aurora_jog", 0.0, -1.0]],
	"armed_jog_backward": [["kwang_jog_bwd", 0.0, -1.0]],
	"armed_jog_left": [["aurora_jog_left", 0.0, -1.0]],
	"armed_jog_right": [["aurora_jog_right", 0.0, -1.0]],
	# Sword drawn: Greystone's planted stance with the blade low, both at
	# ease and in combat. The arm pass below brings the elbows in.
	# GreystoneManny/IdleAO/Idle
	"armed_idle": [["greystone_idle", 0.0, -1.0]],
	"combat_idle": [["greystone_idle", 0.0, -1.0]],
}
## Clips that are one frame held: the piece's [from] pose for HOLD seconds.
const HOLD := {"shield_brace": 1.0}
## Clips that go to the locomotion library (paragon/locomotion/), looped.
const LOCOMOTION: Array[String] = [
	"armed_jog_forward", "armed_jog_backward", "armed_jog_left", "armed_jog_right",
	"armed_idle", "combat_idle",
]
## Clips built only for review (source/built/, never committed): run with
## `-- candidates` to write these instead of CLIPS.
const CANDIDATES := {
	# Forward jogs to choose the locomotion from (looped, played in place).
	"jog_aurora": [["aurora_jog", 0.0, -1.0]],
	"jog_aurora_combat": [["aurora_jog_combat", 0.0, -1.0]],
	"jog_countess": [["countess_jog", 0.0, -1.0]],
	"jog_crunch": [["crunch_jog", 0.0, -1.0]],
	"jog_greystone": [["greystone_jog", 0.0, -1.0]],
	"jog_kallari": [["kallari_jog", 0.0, -1.0]],
	"jog_kwang": [["kwang_jog", 0.0, -1.0]],
	"jog_kwang_nowep": [["kwang_jog_nowep", 0.0, -1.0]],
	"jog_terra": [["terra_jog", 0.0, -1.0]],
	"jog_sparrow": [["sparrow_jog", 0.0, -1.0]],
	"jog_phase": [["phase_jog", 0.0, -1.0]],
	"jog_fengmao": [["fengmao_jog", 0.0, -1.0]],
	"jog_murdock": [["murdock_jog", 0.0, -1.0]],
	# One-handed heavies and idles.
	"heavy_aurora_d": [["aurora_slow_d", 0.0, -1.0]],
	"heavy_aurora_c": [["aurora_slow_c", 0.0, -1.0]],
	"heavy_aurora_b": [["aurora_slow_b", 0.0, -1.0]],
	"heavy_kwang_d": [["kwang_attack_d", 0.0, -1.0]],
	"heavy_kwang_a": [["kwang_attack_a", 0.0, -1.0]],
	"heavy_kwang_c": [["kwang_attack_c", 0.0, -1.0]],
	"heavy_kwang_b": [["kwang_attack_b", 0.0, -1.0]],
	"heavy_greystone_c": [["greystone_attack_c_slow", 0.0, -1.0]],
	"idle_aurora": [["aurora_idle", 0.0, -1.0]],
	"idle_aurora_straight": [["aurora_idle_straight", 0.0, -1.0]],
	"idle_kwang": [["kwang_idle", 0.0, -1.0]],
	"idle_crunch_pose": [["crunch_idle", 0.0, -1.0]],
	"idle_crunch_travel": [["crunch_idle_relaxed", 0.0, -1.0]],
	"punch_crunch_gut": [["crunch_gutpunch", 0.0, -1.0]],
	"punch_crunch_hook": [["crunch_hook", 0.1, 0.9]],
	"punch_crunch_c3": [["crunch_combo_03", 0.0, -1.0]],
	"punch_minion_a": [["minion_combo_a", 0.0, -1.0]],
	"punch_minion_b": [["minion_combo_b", 0.0, -1.0]],
	"punch_riktor": [["riktor_shockingpunch", 0.0, -1.0]],
	"punch_crunch_c1": [["crunch_combo_01", 0.0, -1.0]],
	"punch_crunch_c1f": [["crunch_combo_01_fast", 0.0, -1.0]],
	"punch_crunch_c2": [["crunch_combo_02", 0.0, -1.0]],
	"punch_crunch_c2f": [["crunch_combo_02_fast", 0.0, -1.0]],
	"punch_crunch_upper": [["crunch_uppercut", 0.0, -1.0]],
	"punch_crunch_dash_start": [["crunch_dashcross_start", 0.0, -1.0]],
	"punch_crunch_dash": [["crunch_dashcross", 0.0, -1.0]],
	"block_crunch_hit": [["crunch_hitreact_front", 0.0, -1.0]],
	"jog_crunch_bwd": [["crunch_jog_bwd", 0.0, -1.0]],
	"idle_terra": [["terra_idle", 0.0, -1.0]],
	"idle_steel": [["steel_idle", 0.0, -1.0]],
	"idle_steel_combat": [["steel_idle_combat", 0.0, -1.0]],
	"idle_yin_combat": [["yin_idle_combat", 0.0, -1.0]],
	"idle_murdock": [["murdock_idle", 0.0, -1.0]],
	"idle_wukong": [["wukong_idle", 0.0, -1.0]],
	"idle_kwang_travel": [["kwang_idle_travel", 0.0, -1.0]],
	"idle_zinx_combat": [["zinx_idle_combat", 0.0, -1.0]],
	"idle_serath": [["serath_idle", 0.0, -1.0]],
	"idle_greystone": [["greystone_idle", 0.0, -1.0]],
	"idle_crunch_combat": [["crunch_idle_combat", 0.0, -1.0]],
	"block_greystone_deflect": [["greystone_deflect", 0.0, -1.0]],
	"block_greystone_hit": [["greystone_hit_front", 0.0, -1.0]],
}
const CANDIDATE_DIR := SRC + "built/"
## Tried and left out (2026-12-06, judged on captures of the void):
##   Kallari Attack_Melee_A/B/C, Attack01, Attack_GuardBreak_A/C: dagger
##     blows that leap, flip or spin through the air. Feng Mao Melee_B/C_Fast,
##     Fast_Attack_Var_A: spins and dashes; Melee_A_Fast (a thrust) was the
##     dagger's third light until the dagger took the sword's swings.
##   Crunch Ability_Combo_01-04, _Uppercut, _GutPunch: the combo pieces start
##     mid-punch and read as flailing on the void. Minion Melee_Combo_A-D:
##     two-handed palm shoves and a leap. Khaimera Melee_A-C: open-hand claw
##     swipes. Riktor ShockingPunch: a wide arm sweep.
##   Steel Attack_Melee_A as the sword heavy: it reads as a shield-bash punch
##     (now the unarmed heavy). Greystone and Kwang attacks: two-handed swords.
##     Feng Mao Melee_A/B_Med: spins. Yin Attack_C: chops then raises the blade
##     back up. Terra Primary_Melee_D_slow (B again), Q_swing_B (jumps).
##   Shield guards: Steel Block_Idle (head inside the shield, cowering),
##     Steel_NewShieldPose / Shield_Idle, Feng Mao Shield_Loop / Shield_v2,
##     Terra RMB_* (shield held edge-on out to the side).
##   Kallari HitReact_Front/Back/Left/Right: used for a round as directional
##     flinches; Justin preferred the old Mixamo hit_light / hit_heavy.
##   Shield heavies: Yin Attack_D flings the shield arm out; Steel
##     Attack_Melee_B/C_Normal_V1 and Charge_C hold the shield over the head
##     or crouch deep; Steel Ability_Bash (a shield bash, then a sword cut)
##     and Terra Q_swing_B (jumps) are the runners-up.
##   Block impacts: Murdock Shield_HitReact_B pushes the shield into the
##     face; Shield_Knockback swings the shield wide (a guard break, maybe).
##   Terra Stun_start (drops to the knees). Steel Attack_Melee_Charge_A (shield
##     shove), Attack_GuardBreak_A (kick), ShieldBlock_Deploy (0.2 s).
## Clips that loop (held poses the game replays while they last).
const LOOP: Array[String] = ["shield_guard", "shield_brace", "warhammer_idle"]
## Clips whose hips carry real travel (a step into the blow): baked into
## root motion (RootMotionBaker, HIPS) so the body steps with the feet.
const ROOT_MOTION: Array[String] = ["sword_overhead", "fist_hook", "fist_bash", "sword_heavy_chop"]
## Root-motion clips that keep only their forward travel: Crunch's hook
## shuffles half a body height sideways, which would slide the void.
const FORWARD_ONLY: Array[String] = ["fist_hook"]
## Clip -> share of its hips' and spine's turn about the vertical to keep:
## Terra's first and last swings turn the shoulders past side-on, Crunch's hook
## winds the chest through 250 degrees (Steel's bash through 130).
const TWIST := {"sword_swing_a": 0.45, "sword_swing_c": 0.45, "fist_hook": 0.3, "fist_bash": 0.5}
## Clip -> turn (Euler degrees, skeleton space) given to the left hand, so
## the shield on it faces straight ahead: Murdock carries his shield on the
## forearm, and on the void's hand grip it tipped 11 degrees down and rolled
## 9. Measured in game with the wooden shield in the guard (its face axis
## brought level, keeping its outward turn).
const LEFT_HAND_TURN := {
	"shield_guard": Vector3(-7.6, -1.7, 11.9),
	"shield_impact": Vector3(-7.6, -1.7, 11.9),
	# Greystone's brace carries the forearm across the chest, palm down: the
	# shield on the hand grip lay flat like a tray. Turned to face ahead as
	# in the Murdock guard (measured with the capture runner's shieldprobe_).
	"shield_brace": Vector3(39.9, -61.2, -76.3),
	"shield_brace_impact": Vector3(39.9, -61.2, -76.3),
}
## Clips whose head is brought level at every key (the neck takes the turn):
## Murdock's guard leans the chest back and drops the head 15 degrees, so on
## the void the chin sinks into the chest.
const HEAD_LEVEL: Array[String] = ["shield_guard", "shield_impact"]
## Clip -> share of the chest's forward lean taken out (the spine bends back
## upright, the head going with it): Crunch's guard stands bent forward from
## the hips with the neck reaching out of it.
const STRAIGHTEN := {}
## Clips whose head pitch is left as the animator keyed it (a stun's slump).
const KEEP_HEAD: Array[String] = ["stun_wobble"]
## Clip to write -> the built clip it mirrors left to right.
const MIRROR := {"fist_hook_left": "fist_hook"}

## Source standing in its rest stance, flat-footed: what the feet are levelled by.
const FLAT_FOOT_SOURCE := "aurora_idle"

var _profile := SkeletonProfileHumanoid.new()
var _map: BoneMap
## Side ("Left"/"Right") -> turn applied in the foot bone's own space to every
## key (see _level_feet).
var _foot_fix := {}
## Source name -> its whole clip, retargeted and folded (see the notes).
var _sources := {}


func _initialize() -> void:
	_map = load(BONE_MAP) as BoneMap
	_measure_feet()
	var failed := false
	var candidates := "candidates" in OS.get_cmdline_user_args()
	var clips: Dictionary = CANDIDATES if candidates else CLIPS
	var only: Array = Array(OS.get_cmdline_user_args()).filter(
		func(a: String) -> bool: return a != "candidates"
	)
	for clip_name: String in clips:
		if not only.is_empty() and clip_name not in only:
			continue
		var clip := (
			_hold(clips[clip_name][0], HOLD[clip_name])
			if HOLD.has(clip_name) and not candidates
			else _build(clips[clip_name])
		)
		if clip != null:
			_level_feet(clip)
			# Every clip looks straight ahead: Paragon's necks reach forward
			# on the void's longer neck (the "craning" in a guard or a jog).
			if STRAIGHTEN.has(clip_name):
				_straighten_spine(clip, STRAIGHTEN[clip_name])
			if clip_name not in KEEP_HEAD:
				_level_head(clip)
		if candidates:
			if clip != null and (clip_name.begins_with("jog") or clip_name.begins_with("idle")):
				clip.loop_mode = Animation.LOOP_LINEAR
			if clip == null or ResourceSaver.save(clip, CANDIDATE_DIR + clip_name + ".res") != OK:
				push_error("build_paragon_clips: could not build candidate " + clip_name)
				failed = true
			else:
				print("candidate %s  %.2f s" % [clip_name, clip.length])
			continue
		if clip != null and clip_name in ["warhammer_kwang_b", "warhammer_kwang_d"]:
			clip = PixelModel.mirror_clip(clip)
		if clip != null and LEFT_HAND_TURN.has(clip_name):
			_turn_left_hand(clip, LEFT_HAND_TURN[clip_name])
		if clip != null and clip_name in ["shield_brace", "shield_brace_impact"]:
			_lower_shield_arm(clip)
		if clip != null and clip_name in HEAD_LEVEL:
			_level_head(clip)
		if clip != null and TWIST.has(clip_name):
			_scale_twist(clip, TWIST[clip_name])
		if clip != null and clip_name == "shield_brace_impact":
			# Hold the last pose through the handoff to the looping guard.
			clip.length += 0.30
		if clip != null and (clip_name in LOOP or clip_name in LOCOMOTION):
			clip.loop_mode = Animation.LOOP_LINEAR
		if clip != null and clip_name in LOCOMOTION:
			_pose_carry_arms(clip, clip_name)
		if clip != null and clip_name in ROOT_MOTION:
			clip = RootMotionBaker.bake(clip, RootMotionBaker.Mode.HIPS)
			if clip != null and clip_name in FORWARD_ONLY:
				var track := RootMotionBaker.find_root_track(clip)
				for key in clip.track_get_key_count(track):
					var v: Vector3 = clip.track_get_key_value(track, key)
					clip.track_set_key_value(track, key, Vector3(0.0, v.y, v.z))
		var path := (DIR + "locomotion/" if clip_name in LOCOMOTION else DIR) + clip_name + ".res"
		if clip == null or ResourceSaver.save(clip, path) != OK:
			push_error("build_paragon_clips: could not build " + path)
			failed = true
			continue
		print("%s  %.2f s, %d tracks" % [path, clip.length, clip.get_track_count()])
	for clip_name: String in MIRROR if not candidates else {}:
		var source := load(DIR + MIRROR[clip_name] + ".res") as Animation
		var path := DIR + clip_name + ".res"
		if source == null or ResourceSaver.save(PixelModel.mirror_clip(source), path) != OK:
			push_error("build_paragon_clips: could not build " + path)
			failed = true
			continue
		print("%s  mirrored from %s" % [path, MIRROR[clip_name]])
	quit(1 if failed else 0)


## Keep the footwork and torso of the source clips, with the weight of the
## blade carried near the hip. The swinging arms counter the moving thighs.
func _pose_carry_arms(clip: Animation, clip_name: String) -> void:
	var running := clip_name.begins_with("armed_jog_")
	var lengthwise := clip_name in ["armed_jog_forward", "armed_jog_backward"]
	var stride := clip
	if lengthwise:
		# Read the same leg phase that PixelModel will play in-game.
		stride = clip.duplicate(true) as Animation
		PixelModel.symmetrize_gait(stride, true)
	for side: String in ["Left", "Right"]:
		var weapon_arm := side == "Right"
		var outward := -1.0 if weapon_arm else 1.0
		var arm := side + "UpperArm"
		var forearm := side + "LowerArm"
		var hand := side + "Hand"
		var upper_track := _rotation_track(clip, arm)
		var elbow_track := _rotation_track(clip, forearm)
		var hand_track := _rotation_track(clip, hand)
		for key in clip.track_get_key_count(upper_track):
			var time := clip.track_get_key_time(upper_track, key)
			var chest := _global_pose(clip, "UpperChest", time).basis
			var shoulder := _global_pose(clip, side + "Shoulder", time).basis
			var upper_pose := _global_pose(clip, arm, time)
			var elbow_pose := _global_pose(clip, forearm, time)
			var wrist_pose := _global_pose(clip, hand, time)
			var swing := 0.0
			if running:
				var hips := _global_pose(stride, "Hips", time)
				var thigh := _global_pose(stride, side + "UpperLeg", time).origin
				var knee := _global_pose(stride, side + "LowerLeg", time).origin
				var thigh_forward := (hips.basis.inverse() * (knee - thigh).normalized()).z
				var swing_degrees := 31.0 if weapon_arm else 43.0
				swing = -thigh_forward * swing_degrees * (1.0 if lengthwise else 0.55)
			var upper_pitch := swing - (5.0 if running else 8.0)
			var elbow_bend := (39.0 if weapon_arm else 51.0) if running else 16.0
			var upper_dir := Vector3(outward * 0.22, -1.0, 0.0).rotated(
				Vector3.LEFT, deg_to_rad(upper_pitch)
			)
			var lower_dir := Vector3(outward * 0.04, -1.0, 0.0).rotated(
				Vector3.LEFT, deg_to_rad(upper_pitch + elbow_bend)
			)
			var upper_from := (elbow_pose.origin - upper_pose.origin).normalized()
			var lower_from := (wrist_pose.origin - elbow_pose.origin).normalized()
			# Retain a little of the source motion and the animator's bone twist.
			var tuck := 0.85 if lengthwise or not running else 0.75
			var upper_turn := Quaternion(upper_from, upper_from.slerp(chest * upper_dir.normalized(), tuck))
			var lower_turn := Quaternion(lower_from, lower_from.slerp(chest * lower_dir.normalized(), tuck))
			var upper := Basis(upper_turn) * upper_pose.basis
			var lower := Basis(lower_turn) * elbow_pose.basis
			# The sword follows the wrist without mirroring the full elbow swing.
			var wrist_turn := Quaternion.IDENTITY.slerp(lower_turn, 0.45) if weapon_arm else lower_turn
			var wrist := Basis(wrist_turn) * wrist_pose.basis
			clip.track_set_key_value(upper_track, key, (shoulder.inverse() * upper).get_rotation_quaternion())
			clip.track_set_key_value(elbow_track, key, (upper.inverse() * lower).get_rotation_quaternion())
			clip.track_set_key_value(hand_track, key, (lower.inverse() * wrist).get_rotation_quaternion())


func _rotation_track(clip: Animation, bone: String) -> int:
	return clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D)


## Turns the left hand by [param degrees] in skeleton space at every key
## (its parents' turn is undone and redone around it).
func _turn_left_hand(clip: Animation, degrees: Vector3) -> void:
	var turn := Basis.from_euler(degrees * (PI / 180.0)).get_rotation_quaternion()
	var chain: Array[String] = [
		"Hips", "Spine", "Chest", "UpperChest", "LeftShoulder", "LeftUpperArm", "LeftLowerArm"
	]
	var hand := clip.find_track(NodePath("%GeneralSkeleton:LeftHand"), Animation.TYPE_ROTATION_3D)
	for key in clip.track_get_key_count(hand):
		var time := clip.track_get_key_time(hand, key)
		var parent := Quaternion.IDENTITY
		for bone in chain:
			var track := clip.find_track(
				NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D
			)
			parent *= (
				clip.rotation_track_interpolate(track, time)
				if track >= 0
				else _profile.get_reference_pose(_profile.find_bone(bone)).basis.get_rotation_quaternion()
			)
		var local: Quaternion = clip.track_get_key_value(hand, key)
		clip.track_set_key_value(hand, key, (parent.inverse() * turn * parent * local).normalized())


## Lower the shield towards the chest and tuck the elbow under the wrist.
## Swivelling around the shoulder-to-wrist axis keeps the shield's reach.
func _lower_shield_arm(clip: Animation) -> void:
	var arm := clip.find_track(^"%GeneralSkeleton:LeftUpperArm", Animation.TYPE_ROTATION_3D)
	var hand := clip.find_track(^"%GeneralSkeleton:LeftHand", Animation.TYPE_ROTATION_3D)
	for key in clip.track_get_key_count(arm):
		var time := clip.track_get_key_time(arm, key)
		var shoulder := _global_pose(clip, "LeftUpperArm", time)
		var wrist := _global_pose(clip, "LeftHand", time)
		var reach := wrist.origin - shoulder.origin
		var axis := Vector3.UP.cross(reach).normalized()
		var tilt := Quaternion(axis, deg_to_rad(14.0))
		var tuck := Quaternion((tilt * reach).normalized(), deg_to_rad(-70.0))
		var parent := _global_pose(clip, "LeftShoulder", time).basis.get_rotation_quaternion()
		var arm_rotation := (
			parent.inverse() * tuck * tilt * shoulder.basis.get_rotation_quaternion()
		).normalized()
		clip.track_set_key_value(arm, key, arm_rotation)
		var forearm := _global_pose(clip, "LeftLowerArm", time).basis.get_rotation_quaternion()
		var grip := (forearm.inverse() * wrist.basis.get_rotation_quaternion()).normalized()
		clip.track_set_key_value(hand, key, grip)


## Manny's foot bone points down to the ball (its ankle sits high over a
## sloped instep), the humanoid profile's straight ahead: retargeted as is,
## every Paragon clip stands the void on its toes (about 27 degrees). The
## turn that brings a standing foot level, in the foot's own space, is the
## same in every clip: measured once on FLAT_FOOT_SOURCE.
func _measure_feet() -> void:
	var clip := _source(FLAT_FOOT_SOURCE)
	for side in ["Left", "Right"]:
		var foot := _global_pose(clip, side + "Foot", 0.0)
		var toes := _global_pose(clip, side + "Toes", 0.0)
		var along := toes.origin - foot.origin
		var level := Vector3(along.x, 0.0, along.z)
		var lift := Quaternion(along.normalized(), level.normalized())
		var rot := foot.basis.get_rotation_quaternion()
		_foot_fix[side] = (rot.inverse() * lift * rot).normalized()
		print("feet: %s lifted %.1f degrees" % [side, rad_to_deg(lift.get_angle())])


## Applies the foot turn (_measure_feet) to every key of both feet.
func _level_feet(clip: Animation) -> void:
	for side: String in _foot_fix:
		var track := clip.find_track(
			NodePath("%GeneralSkeleton:" + side + "Foot"), Animation.TYPE_ROTATION_3D
		)
		if track < 0:
			continue
		for key in clip.track_get_key_count(track):
			var local: Quaternion = clip.track_get_key_value(track, key)
			clip.track_set_key_value(track, key, (local * _foot_fix[side]).normalized())


## Skeleton-space pose of [param bone] in [param clip] (profile rest where
## a bone has no track).
func _global_pose(clip: Animation, bone: String, time: float) -> Transform3D:
	var index := _profile.find_bone(bone)
	var parent := String(_profile.get_bone_parent(index))
	var local := _profile.get_reference_pose(index)
	var rot := clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D)
	if rot >= 0:
		local.basis = Basis(clip.rotation_track_interpolate(rot, time))
	var pos := clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_POSITION_3D)
	if pos >= 0:
		local.origin = clip.position_track_interpolate(pos, time)
	if parent == "" or parent == "Root" or bone == "Hips":
		return local
	return _global_pose(clip, parent, time) * local


## Takes [param amount] of the chest's forward lean out at every key, by
## turning the Spine bone about the model's side-to-side axis.
func _straighten_spine(clip: Animation, amount: float) -> void:
	var spine := clip.find_track(NodePath("%GeneralSkeleton:Spine"), Animation.TYPE_ROTATION_3D)
	if spine < 0:
		return
	for key in clip.track_get_key_count(spine):
		var time := clip.track_get_key_time(spine, key)
		var parent := Quaternion.IDENTITY
		parent *= _pose(clip, "Hips", time)
		var chest := parent * _pose(clip, "Spine", time)
		for bone in ["Chest", "UpperChest"]:
			chest *= _pose(clip, bone, time)
		var up := Basis(chest) * Vector3.UP
		var lean := atan2(up.z, up.y)
		var turn := Quaternion(Vector3.RIGHT, -lean * amount)
		var local: Quaternion = clip.track_get_key_value(spine, key)
		clip.track_set_key_value(spine, key, (parent.inverse() * turn * parent * local).normalized())


## Pitches the neck at every key so the head looks level ahead (its turn to
## the side kept).
func _level_head(clip: Animation) -> void:
	var neck := clip.find_track(NodePath("%GeneralSkeleton:Neck"), Animation.TYPE_ROTATION_3D)
	for key in clip.track_get_key_count(neck):
		var time := clip.track_get_key_time(neck, key)
		var chest := Quaternion.IDENTITY
		for bone in ["Hips", "Spine", "Chest", "UpperChest"]:
			chest *= _pose(clip, bone, time)
		var head := chest * _pose(clip, "Neck", time) * _pose(clip, "Head", time)
		var ahead := Basis(head) * Vector3.BACK
		var level := Vector3(ahead.x, 0.0, ahead.z)
		if level.length_squared() < 0.0001:
			continue
		var lift := Quaternion(ahead.normalized(), level.normalized())
		var local: Quaternion = clip.track_get_key_value(neck, key)
		clip.track_set_key_value(neck, key, (chest.inverse() * lift * chest * local).normalized())


func _pose(clip: Animation, bone: String, time: float) -> Quaternion:
	var track := clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D)
	if track >= 0:
		return clip.rotation_track_interpolate(track, time)
	return _profile.get_reference_pose(_profile.find_bone(bone)).basis.get_rotation_quaternion()


## Keeps [param amount] of the turn about each bone's own up axis (its Y,
## along the spine) for the hips and spine bones, the bend and lean whole.
func _scale_twist(clip: Animation, amount: float) -> void:
	for bone in ["Hips", "Spine", "Chest", "UpperChest"]:
		var track := clip.find_track(
			NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D
		)
		if track < 0:
			continue
		var rest := _profile.get_reference_pose(_profile.find_bone(bone)).basis.get_rotation_quaternion()
		for key in clip.track_get_key_count(track):
			var pose: Quaternion = rest.inverse() * (clip.track_get_key_value(track, key) as Quaternion)
			# Swing-twist split about Y.
			var twist := Quaternion(0.0, pose.y, 0.0, pose.w).normalized()
			var swing := pose * twist.inverse()
			var kept := Quaternion.IDENTITY.slerp(twist, amount)
			clip.track_set_key_value(track, key, (rest * swing * kept).normalized())


## [param piece]'s [from] pose held still for [param seconds] (a static
## guard: Paragon has no held blocks, only deflect twitches).
func _hold(piece: Array, seconds: float) -> Animation:
	var raw := _source(piece[0])
	if raw == null:
		return null
	var out := Animation.new()
	out.length = seconds
	var at: float = piece[1]
	for track in raw.get_track_count():
		var index := out.add_track(raw.track_get_type(track))
		out.track_set_path(index, raw.track_get_path(track))
		for time: float in [0.0, seconds]:
			if raw.track_get_type(track) == Animation.TYPE_POSITION_3D:
				out.position_track_insert_key(index, time, raw.position_track_interpolate(track, at))
			else:
				out.rotation_track_insert_key(index, time, raw.rotation_track_interpolate(track, at))
	return out


func _build(pieces: Array) -> Animation:
	var out := Animation.new()
	var at := 0.0
	for piece: Array in pieces:
		var raw := _source(piece[0])
		if raw == null:
			return null
		var from: float = piece[1]
		var to: float = raw.length if piece[2] < 0.0 else piece[2]
		var length := absf(to - from)
		for track in raw.get_track_count():
			var path := raw.track_get_path(track)
			var type := raw.track_get_type(track)
			if out.find_track(path, type) < 0:
				out.track_set_path(out.add_track(type), path)
		var steps := maxi(roundi(length * FPS), 1)
		# A piece starts on the pose the last one ended on: skip its first key.
		for step in range(0 if at == 0.0 else 1, steps + 1):
			var t := length * step / steps
			var source_time := lerpf(from, to, float(step) / steps)
			for track in out.get_track_count():
				var raw_track := raw.find_track(out.track_get_path(track), out.track_get_type(track))
				if raw_track < 0:
					continue
				if out.track_get_type(track) == Animation.TYPE_POSITION_3D:
					out.position_track_insert_key(
						track, at + t, raw.position_track_interpolate(raw_track, source_time)
					)
				else:
					out.rotation_track_insert_key(
						track, at + t, raw.rotation_track_interpolate(raw_track, source_time)
					)
		at += length
	out.length = at
	return out


## The whole [param source_name] clip on the humanoid profile, with the
## unmapped spine bones' turns folded into the mapped ones (cached).
func _source(source_name: String) -> Animation:
	if _sources.has(source_name):
		return _sources[source_name]
	var target := _first_clip(SRC + source_name + ".fbx")
	var raw_scene := _instance(SRC + "raw/" + source_name + ".fbx")
	if target == null or raw_scene == null:
		push_error("build_paragon_clips: %s is not imported (see the setup notes)" % source_name)
		return null
	var raw_skeleton := raw_scene.find_child("Skeleton3D", true, false) as Skeleton3D
	var raw_player := raw_scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var raw := raw_player.get_animation(raw_player.get_animation_list()[0])
	var folded := _fold(target, raw, raw_skeleton)
	raw_scene.free()
	_sources[source_name] = folded
	return folded


func _fold(target: Animation, raw: Animation, skeleton: Skeleton3D) -> Animation:
	var prefix := _skeleton_prefix(target)
	var raw_prefix := String(raw.track_get_path(0)).get_slice(":", 0)
	var bones: Array[String] = []  # profile bones that are mapped
	var raw_index := {}  # profile bone -> raw bone index
	var mapped := {}  # raw bone index -> true
	for i in _profile.bone_size:
		var bone := String(_profile.get_bone_name(i))
		var raw_name := String(_map.get_skeleton_bone_name(bone))
		var index := skeleton.find_bone(raw_name) if raw_name != "" else -1
		if index < 0:
			continue
		bones.append(bone)
		raw_index[bone] = index
		mapped[index] = true
	var out := Animation.new()
	out.length = target.length
	var tracks := {}
	for bone in bones:
		if bone == "Root":
			continue
		tracks[bone] = out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(tracks[bone], NodePath(prefix + ":" + bone))
	var hips_position := out.add_track(Animation.TYPE_POSITION_3D)
	out.track_set_path(hips_position, NodePath(prefix + ":Hips"))
	var steps := maxi(roundi(target.length * FPS), 1)
	for step in steps + 1:
		var time := target.length * step / steps
		var full := _raw_globals(raw, raw_prefix, skeleton, time, {})
		var rest_between := _raw_globals(raw, raw_prefix, skeleton, time, mapped)
		var retargeted := {}  # profile bone -> global rotation in the target clip
		var new := {}
		for bone in bones:
			var parent := String(_profile.get_bone_parent(_profile.find_bone(bone)))
			var local := _target_rotation(target, prefix, bone)
			var parent_global: Quaternion = retargeted.get(parent, Quaternion.IDENTITY)
			retargeted[bone] = parent_global * _sample(target, prefix, bone, time, local)
			var i: int = raw_index[bone]
			new[bone] = (
				full[i].basis.get_rotation_quaternion()
				* rest_between[i].basis.get_rotation_quaternion().inverse()
				* retargeted[bone]
			)
		for bone in bones:
			if bone == "Root":
				continue
			var parent := String(_profile.get_bone_parent(_profile.find_bone(bone)))
			# Hips: the root bone is dropped (it only carries travel), so the
			# hips' turn is taken in the skeleton's own space.
			var parent_global: Quaternion = (
				Quaternion.IDENTITY if bone == "Hips" else new.get(parent, Quaternion.IDENTITY)
			)
			out.rotation_track_insert_key(
				tracks[bone], time, (parent_global.inverse() * new[bone]).normalized()
			)
		out.position_track_insert_key(hips_position, time, _hips_position(target, prefix, time))
	return out


## Global transforms of every raw bone at [param time]; bones in
## [param rest_except] keep their animation, every other bone is at rest
## (pass {} to animate them all).
func _raw_globals(
	raw: Animation, prefix: String, skeleton: Skeleton3D, time: float, rest_except: Dictionary
) -> Array[Transform3D]:
	var globals: Array[Transform3D] = []
	globals.resize(skeleton.get_bone_count())
	for i in skeleton.get_bone_count():
		var rest := skeleton.get_bone_rest(i)
		var local := rest
		if rest_except.is_empty() or rest_except.has(i):
			var path := NodePath(prefix + ":" + skeleton.get_bone_name(i))
			var rot := raw.find_track(path, Animation.TYPE_ROTATION_3D)
			var pos := raw.find_track(path, Animation.TYPE_POSITION_3D)
			local = Transform3D(
				(
					Basis(raw.rotation_track_interpolate(rot, time))
					if rot >= 0
					else rest.basis.orthonormalized()
				),
				raw.position_track_interpolate(pos, time) if pos >= 0 else rest.origin
			)
		var parent := skeleton.get_bone_parent(i)
		globals[i] = local if parent < 0 else globals[parent] * local
	return globals


## Rotation of [param bone] in [param clip] at [param time], or
## [param fallback] when the clip has no track for it.
func _sample(
	clip: Animation, prefix: String, bone: String, time: float, fallback: Quaternion
) -> Quaternion:
	var track := clip.find_track(NodePath(prefix + ":" + bone), Animation.TYPE_ROTATION_3D)
	return clip.rotation_track_interpolate(track, time) if track >= 0 else fallback


## The profile's rest turn for [param bone] (what an untracked bone holds).
func _target_rotation(_clip: Animation, _prefix: String, bone: String) -> Quaternion:
	var index := _profile.find_bone(bone)
	return _profile.get_reference_pose(index).basis.get_rotation_quaternion()


## Hips position in the skeleton's space (the dropped root bone's move and
## turn included), in the retargeted clip's units.
func _hips_position(clip: Animation, prefix: String, time: float) -> Vector3:
	var hips := clip.find_track(NodePath(prefix + ":Hips"), Animation.TYPE_POSITION_3D)
	var position := (
		clip.position_track_interpolate(hips, time)
		if hips >= 0
		else _profile.get_reference_pose(_profile.find_bone("Hips")).origin
	)
	var root_rot := clip.find_track(NodePath(prefix + ":Root"), Animation.TYPE_ROTATION_3D)
	var root_pos := clip.find_track(NodePath(prefix + ":Root"), Animation.TYPE_POSITION_3D)
	var root := Transform3D(
		Basis(clip.rotation_track_interpolate(root_rot, time)) if root_rot >= 0 else Basis(),
		clip.position_track_interpolate(root_pos, time) if root_pos >= 0 else Vector3.ZERO
	)
	return root * position


func _skeleton_prefix(clip: Animation) -> String:
	for track in clip.get_track_count():
		var path := String(clip.track_get_path(track))
		if path.ends_with(":Hips"):
			return path.get_slice(":", 0)
	return "%GeneralSkeleton"


func _instance(path: String) -> Node:
	var scene := load(path) as PackedScene
	return scene.instantiate() if scene != null else null


func _first_clip(path: String) -> Animation:
	var scene := _instance(path)
	if scene == null:
		return null
	var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clip: Animation = null
	if player != null and not player.get_animation_list().is_empty():
		clip = player.get_animation(player.get_animation_list()[0])
	scene.free()
	return clip
