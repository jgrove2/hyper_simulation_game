extends SceneTree
## Prints where a bone of a humanoid clip is (profile reference skeleton,
## hips height = 1), every 1/30 s, to time the phases of a swing:
##   godot --headless --path . -s tools/godot/probe_clip.gd -- <clip.res> [Bone ...]

var _profile := SkeletonProfileHumanoid.new()


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var clip := load(args[0]) as Animation
	var bones: Array = args.slice(1) if args.size() > 1 else ["RightHand"]
	var steps := roundi(clip.length * 30.0)
	for step in steps + 1:
		var time := clip.length * step / steps
		var line := "%.3f" % time
		for bone: String in bones:
			var p := _global(clip, bone, time).origin
			line += "  %s %.2f %.2f %.2f" % [bone, p.x, p.y, p.z]
		print(line)
	quit()


func _global(clip: Animation, bone: String, time: float) -> Transform3D:
	var index := _profile.find_bone(bone)
	var parent := String(_profile.get_bone_parent(index))
	var rest := _profile.get_reference_pose(index)
	var local := rest
	var rot := clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_ROTATION_3D)
	if rot >= 0:
		local.basis = Basis(clip.rotation_track_interpolate(rot, time))
	var pos := clip.find_track(NodePath("%GeneralSkeleton:" + bone), Animation.TYPE_POSITION_3D)
	if pos >= 0:
		local.origin = clip.position_track_interpolate(pos, time)
	if parent == "" or parent == "Root":
		return local
	return _global(clip, parent, time) * local
