extends GdUnitTestSuite
## RootMotionBaker: a clip's ground travel moves to the RootMotion track.

const HIPS := ^"%GeneralSkeleton:Hips"
const ROOT := ^"%GeneralSkeleton:Root"


## Hips that lunge 0.4 forward (+Z, the model's front) and come back 0.1.
func _lunge() -> Animation:
	var clip := Animation.new()
	clip.length = 1.0
	var hips := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(hips, HIPS)
	clip.position_track_insert_key(hips, 0.0, Vector3(0.05, 1.0, 0.0))
	clip.position_track_insert_key(hips, 0.5, Vector3(0.05, 0.8, 0.4))
	clip.position_track_insert_key(hips, 1.0, Vector3(0.05, 1.0, 0.3))
	return clip


func test_hips_travel_becomes_root_motion() -> void:
	var baked := RootMotionBaker.bake(_lunge(), RootMotionBaker.Mode.HIPS)
	assert_int(RootMotionBaker.find_root_track(baked)).is_greater_equal(0)
	assert_vector(RootMotionBaker.displacement(baked, 0.0, 0.5)).is_equal_approx(
		Vector3(0, 0, 0.4), Vector3.ONE * 0.0001
	)
	assert_vector(RootMotionBaker.displacement(baked, 0.0, 1.0)).is_equal_approx(
		Vector3(0, 0, 0.3), Vector3.ONE * 0.0001
	)


func test_hips_keep_their_height_but_not_their_travel() -> void:
	var baked := RootMotionBaker.bake(_lunge(), RootMotionBaker.Mode.HIPS)
	var hips := baked.find_track(HIPS, Animation.TYPE_POSITION_3D)
	var mid := baked.position_track_interpolate(hips, 0.5)
	assert_vector(mid).is_equal_approx(Vector3(0.05, 0.8, 0.0), Vector3.ONE * 0.0001)


func test_world_hips_are_unchanged_by_the_bake() -> void:
	# Root travel + baked hips = the original hips, at every moment: the
	# feet (children of the hips) land where the clip put them.
	var original := _lunge()
	var baked := RootMotionBaker.bake(original, RootMotionBaker.Mode.HIPS)
	var hips := baked.find_track(HIPS, Animation.TYPE_POSITION_3D)
	var source := original.find_track(HIPS, Animation.TYPE_POSITION_3D)
	for t in [0.0, 0.2, 0.5, 0.77, 1.0]:
		var rebuilt := (
			baked.position_track_interpolate(hips, t) + RootMotionBaker.displacement(baked, 0.0, t)
		)
		assert_vector(rebuilt).is_equal_approx(
			original.position_track_interpolate(source, t), Vector3.ONE * 0.0001
		)


func test_root_bone_travel_becomes_root_motion_and_the_bone_goes() -> void:
	var clip := _lunge()
	var root := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(root, ROOT)
	clip.position_track_insert_key(root, 0.0, Vector3(0.0, 0.0, 0.0))
	clip.position_track_insert_key(root, 1.0, Vector3(0.0, 0.1, 1.2))
	var turn := clip.add_track(Animation.TYPE_ROTATION_3D)
	clip.track_set_path(turn, ROOT)
	clip.rotation_track_insert_key(turn, 0.0, Quaternion.IDENTITY)
	var baked := RootMotionBaker.bake(clip)
	assert_int(baked.find_track(ROOT, Animation.TYPE_POSITION_3D)).is_equal(-1)
	assert_int(baked.find_track(ROOT, Animation.TYPE_ROTATION_3D)).is_equal(-1)
	# Ground travel only: the root's rise is not motion.
	assert_vector(RootMotionBaker.displacement(baked, 0.0, 1.0)).is_equal_approx(
		Vector3(0, 0, 1.2), Vector3.ONE * 0.0001
	)
	# The hips are untouched in ROOT_BONE mode.
	var hips := baked.find_track(HIPS, Animation.TYPE_POSITION_3D)
	assert_float(baked.position_track_interpolate(hips, 0.5).z).is_equal_approx(0.4, 0.0001)


func test_baking_twice_changes_nothing() -> void:
	var baked := RootMotionBaker.bake(_lunge())
	assert_object(RootMotionBaker.bake(baked)).is_same(baked)


func test_mirrored_clip_mirrors_the_travel() -> void:
	var clip := _lunge()
	var hips := clip.find_track(HIPS, Animation.TYPE_POSITION_3D)
	clip.track_set_key_value(hips, 2, Vector3(0.25, 1.0, 0.3))
	var baked := RootMotionBaker.bake(clip)
	var mirrored := PixelModel.mirror_clip(baked)
	var a := RootMotionBaker.displacement(baked, 0.0, 1.0)
	var b := RootMotionBaker.displacement(mirrored, 0.0, 1.0)
	assert_vector(b).is_equal_approx(Vector3(-a.x, a.y, a.z), Vector3.ONE * 0.0001)


func test_shared_library_attack_and_hit_clips_are_baked() -> void:
	var library := load("res://assets/characters/void_creature/animations/combat.tres") as AnimationLibrary
	for clip in [&"hook_punch", &"hook_punch_left", &"sword_heavy", &"hit_light", &"hit_heavy"]:
		var anim := library.get_animation(clip)
		assert_int(RootMotionBaker.find_root_track(anim)).override_failure_message(
			"%s has no root motion" % clip
		).is_greater_equal(0)
		# A sane bake: no jumps (under 6 hips-heights a second).
		assert_float(RootMotionBaker.peak_speed(anim)).is_less(6.0)
