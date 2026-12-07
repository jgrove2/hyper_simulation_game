extends "res://tools/godot/build_paragon_clips.gd"
## Builds the directional flinches (hit_<front|back|left|right>_<light|heavy>)
## from Paragon hit reactions, through the same retarget and spine fold as
## build_paragon_clips.gd (see its setup notes; stage the sources with
## tools/paragon/stage_paragon.py, the pack paths are noted below).
##
##   godot --headless --path . -s tools/godot/build_hit_react_clips.gd
##   godot --headless --path . -s tools/godot/build_hit_react_clips.gd -- candidates
##
## "candidates" writes every staged source in CANDIDATES, whole, to
## paragon/source/built/ (gitignored) for side-by-side captures instead.

## Clip to write -> [source, from, to] (to -1 = its end). "Front" is the side
## the blow lands on: hit_front_* is struck from ahead and rocks back.
## Light blows (Crunch, unarmed brawler): a short, tight jolt that keeps the
## guard. Heavy ones (Greystone): the whole body rocks away from the blow.
## From the front the Mixamo hit_light / hit_heavy stay (Justin's pick over
## Kallari's directional set, 2026-12-06), so there are no hit_front_* here.
const HIT_CLIPS := {
	# CrunchManny/HitReact/HitReact_Back, _Left, _Right
	"hit_back_light": [["crunch_hit_back", 0.0, -1.0]],
	"hit_left_light": [["crunch_hit_left", 0.0, -1.0]],
	"hit_right_light": [["crunch_hit_right", 0.0, -1.0]],
	# GreystoneManny/HitReact_Back, _Left, _Right
	"hit_back_heavy": [["greystone_hit_back", 0.0, -1.0]],
	"hit_left_heavy": [["greystone_hit_left", 0.0, -1.0]],
	"hit_right_heavy": [["greystone_hit_right", 0.0, -1.0]],
}
## Staged sources tried for the flinches.
const CANDIDATES: Array[String] = [
	"aurora_hit_back", "aurora_hit_front", "aurora_hit_left", "aurora_hit_right", "aurora_knock_bwd", "aurora_knock_fwd", "crunch_hit_back", "crunch_hit_front", "crunch_hit_left", "crunch_hit_right", "greystone_hit_back", "greystone_hit_front", "greystone_hit_left", "greystone_hit_right", "kwang_hit_bwd", "kwang_hit_fwd", "kwang_hit_left", "kwang_hit_right", "kwang_knock_bwd", "kwang_knock_fwd", "murdock_hit_bwd", "murdock_hit_fwd", "murdock_hit_left", "murdock_hit_right", "terra_hit_back", "terra_hit_front", "terra_hit_left", "terra_hit_right", "terra_knock_back", "terra_knock_front",
]
## No root motion: the hips sway out and come back to where they started
## (the travel nets to zero), so the body stays put and the push comes from
## the knock-back (MovementComponent.push) along the blow's own line.


func _initialize() -> void:
	_map = load(BONE_MAP) as BoneMap
	var candidates := "candidates" in OS.get_cmdline_user_args()
	var jobs := {}
	if candidates:
		for source in CANDIDATES:
			jobs[source] = [[source, 0.0, -1.0]]
	else:
		jobs = HIT_CLIPS
	var failed := false
	for clip_name: String in jobs:
		var clip := _build(jobs[clip_name])
		var path := (SRC + "built/" if candidates else DIR) + clip_name + ".res"
		if clip == null or ResourceSaver.save(clip, path) != OK:
			push_error("build_hit_react_clips: could not build " + path)
			failed = true
			continue
		print("%s  %.2f s" % [path, clip.length])
	quit(1 if failed else 0)
