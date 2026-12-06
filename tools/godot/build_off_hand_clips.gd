extends SceneTree
## Builds the off hand's draw and sheathe clips (dual wielding, see
## WeaponVisualComponent.is_off_hand): the main hand's clips mirrored left
## to right, so the left hand draws from the right hip, with the right arm
## held in the armed idle (it already holds the main weapon). Re-run after
## changing the source clips:
##   godot --headless --path . -s tools/godot/build_off_hand_clips.gd

const DIR := "res://assets/characters/void_creature/animations/"
## Clip to write -> the main hand's clip it mirrors.
const CLIPS := {"sword_draw_left": "sword_draw", "sword_sheathe_left": "sword_sheathe"}
## The pose the right arm keeps meanwhile (its first frame).
const ARMED_IDLE := "sword_idle"
const RIGHT_ARM: Array[String] = ["RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand"]


func _initialize() -> void:
	var idle := load(DIR + ARMED_IDLE + ".res") as Animation
	var failed := false
	for clip_name: String in CLIPS:
		var source := load(DIR + CLIPS[clip_name] + ".res") as Animation
		var clip := PixelModel.mirror_clip(source)
		for bone in RIGHT_ARM:
			var path := NodePath("%GeneralSkeleton:" + bone)
			var held := idle.find_track(path, Animation.TYPE_ROTATION_3D)
			var track := clip.find_track(path, Animation.TYPE_ROTATION_3D)
			if held < 0 or track < 0:
				continue
			var pose := idle.rotation_track_interpolate(held, 0.0)
			for key in clip.track_get_key_count(track):
				clip.track_set_key_value(track, key, pose)
		var path := DIR + clip_name + ".res"
		if ResourceSaver.save(clip, path) != OK:
			push_error("build_off_hand_clips: could not save " + path)
			failed = true
			continue
		print("%s  %.2f s, mirrored from %s" % [path, clip.length, CLIPS[clip_name]])
	quit(1 if failed else 0)
