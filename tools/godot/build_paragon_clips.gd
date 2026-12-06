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
	# Sword light combo (Terra, sword and shield): three swings from guard,
	# cut before the long held follow-through (the fade-out returns to guard).
	# terramanny/Attack/Primary_Melee_A_slow, _B_slow, _C_slow
	"sword_swing_a": [["terra_melee_a", 0.0, 1.1]],
	"sword_swing_b": [["terra_melee_b", 0.0, 1.0]],
	"sword_swing_c": [["terra_melee_c", 0.0, 1.0]],
	# Sword heavy (Steel): a short, committed downward chop.
	# steelmanny/Attack/Steel_Attack_Melee_A_Normal_V1
	"sword_chop": [["steel_melee_a", 0.0, -1.0]],
	# Shield guard (Steel): shield up over the chest and head, loops.
	# steelmanny/Ability/Steel_Ability_Block_Idle
	"shield_guard": [["steel_block_idle", 0.0, -1.0]],
	# Directional flinches (Kallari). KallariManny/HitReact_Front/Back/Left/Right
	"hit_front_light": [["kallari_hitreact_front", 0.0, -1.0]],
	"hit_back_light": [["kallari_hitreact_back", 0.0, -1.0]],
	"hit_left_light": [["kallari_hitreact_left", 0.0, -1.0]],
	"hit_right_light": [["kallari_hitreact_right", 0.0, -1.0]],
	# Stun (Kallari): a dazed, swaying stoop. KallariManny/Stun_Idle
	"stun_wobble": [["kallari_stun_idle", 0.0, -1.0]],
}
## Tried and left out (2026-12-06, judged on captures of the void):
##   Kallari Attack_Melee_A/B/C, Attack01, Attack_GuardBreak_A/C: dagger
##     blows that leap, flip or spin through the air.
##   Crunch Ability_Combo_01-04, _Hook, _Uppercut: made for huge arms; on
##     the void the fists never reach out, and the stance is a wide crouch.
##   Terra Primary_Melee_D_slow (B again), Q_swing_B (jumps), RMB_* (shield
##     held edge-on out to the side), Stun_start (drops to the knees).
##   Steel Attack_Melee_Charge_A (shield shove), Attack_GuardBreak_A (kick),
##     ShieldBlock_Deploy (0.2 s; the guard's fade-in does the same).
## Clips that loop (held poses the game replays while they last).
const LOOP: Array[String] = ["shield_guard"]
## Clips whose hips carry real travel (a step into the blow): baked into
## root motion (RootMotionBaker, HIPS) so the body steps with the feet.
const ROOT_MOTION: Array[String] = ["sword_chop"]
## Clip to write -> the built clip it mirrors left to right.
const MIRROR := {}

var _profile := SkeletonProfileHumanoid.new()
var _map: BoneMap
## Source name -> its whole clip, retargeted and folded (see the notes).
var _sources := {}


func _initialize() -> void:
	_map = load(BONE_MAP) as BoneMap
	var failed := false
	for clip_name: String in CLIPS:
		var clip := _build(CLIPS[clip_name])
		if clip != null and clip_name in LOOP:
			clip.loop_mode = Animation.LOOP_LINEAR
		if clip != null and clip_name in ROOT_MOTION:
			clip = RootMotionBaker.bake(clip, RootMotionBaker.Mode.HIPS)
		var path := DIR + clip_name + ".res"
		if clip == null or ResourceSaver.save(clip, path) != OK:
			push_error("build_paragon_clips: could not build " + path)
			failed = true
			continue
		print("%s  %.2f s, %d tracks" % [path, clip.length, clip.get_track_count()])
	for clip_name: String in MIRROR:
		var source := load(DIR + MIRROR[clip_name] + ".res") as Animation
		var path := DIR + clip_name + ".res"
		if source == null or ResourceSaver.save(PixelModel.mirror_clip(source), path) != OK:
			push_error("build_paragon_clips: could not build " + path)
			failed = true
			continue
		print("%s  mirrored from %s" % [path, MIRROR[clip_name]])
	quit(1 if failed else 0)


func _build(pieces: Array) -> Animation:
	var out := Animation.new()
	var at := 0.0
	for piece: Array in pieces:
		var raw := _source(piece[0])
		if raw == null:
			return null
		var from: float = piece[1]
		var length: float = (raw.length if piece[2] < 0.0 else piece[2]) - from
		for track in raw.get_track_count():
			var path := raw.track_get_path(track)
			var type := raw.track_get_type(track)
			if out.find_track(path, type) < 0:
				out.track_set_path(out.add_track(type), path)
		var steps := maxi(roundi(length * FPS), 1)
		# A piece starts on the pose the last one ended on: skip its first key.
		for step in range(0 if at == 0.0 else 1, steps + 1):
			var t := length * step / steps
			for track in out.get_track_count():
				var raw_track := raw.find_track(out.track_get_path(track), out.track_get_type(track))
				if raw_track < 0:
					continue
				if out.track_get_type(track) == Animation.TYPE_POSITION_3D:
					out.position_track_insert_key(
						track, at + t, raw.position_track_interpolate(raw_track, from + t)
					)
				else:
					out.rotation_track_insert_key(
						track, at + t, raw.rotation_track_interpolate(raw_track, from + t)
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
