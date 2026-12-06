extends SceneTree
## Bakes root motion into humanoid clips on disk (RootMotionBaker): each
## clip's ground travel goes to the RootMotion track that PixelModel's root
## motion tree extracts, so the body travels with the feet instead of the
## hips sliding off the collider. Clips that already have the track are left
## alone, so it is safe to run again.
##
##   godot --headless --path . -s tools/godot/bake_root_motion.gd
##       bakes CLIPS below (the shared library's attack and hit clips)
##   godot --headless --path . -s tools/godot/bake_root_motion.gd -- \
##       res://path/clip.res [res://path/other.res ...] [--mode=root_bone|hips|auto]
##       bakes the clips given (new mocap clips: see docs/combat_animation.md)

const DIR := "res://assets/characters/void_creature/animations/"
## Shared-library clips whose hips carry real travel: lunges into a blow,
## a stagger back from a hit. (hook_punch and sword_heavy are baked by
## build_ual2_clips.gd as it builds them; listed here too for old copies.)
const CLIPS: Array[String] = [
	"ual2/hook_punch.res",
	"ual2/hook_punch_left.res",
	"ual2/sword_heavy.res",
	"hit_light.res",
	"hit_heavy.res",
]


func _initialize() -> void:
	var paths: Array[String] = []
	var mode := RootMotionBaker.Mode.AUTO
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--mode="):
			match arg.trim_prefix("--mode="):
				"root_bone":
					mode = RootMotionBaker.Mode.ROOT_BONE
				"hips":
					mode = RootMotionBaker.Mode.HIPS
		else:
			paths.append(arg)
	if paths.is_empty():
		for clip in CLIPS:
			paths.append(DIR + clip)
	var failed := false
	for path in paths:
		var clip := load(path) as Animation
		if clip == null:
			push_error("bake_root_motion: cannot load " + path)
			failed = true
			continue
		if RootMotionBaker.find_root_track(clip) >= 0:
			print("%s  already baked" % path)
			continue
		var baked := RootMotionBaker.bake(clip, mode)
		if baked == null or ResourceSaver.save(baked, path) != OK:
			push_error("bake_root_motion: could not bake " + path)
			failed = true
			continue
		var travel := RootMotionBaker.displacement(baked, 0.0, baked.length)
		print(
			"%s  net travel %s, peak %.2f units/s"
			% [path, travel, RootMotionBaker.peak_speed(baked)]
		)
	quit(1 if failed else 0)
