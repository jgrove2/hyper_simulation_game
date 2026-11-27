extends GdUnitTestSuite

const BUILDER := preload("res://tools/build_character_frames.gd")


func test_parses_simple_name() -> void:
	assert_dict(BUILDER.parse_sheet_name("unarmed_walk_body")).is_equal({"set": "unarmed", "anim": "walk", "layer": "body"})


func test_parses_compound_anim_and_layer() -> void:
	assert_dict(BUILDER.parse_sheet_name("sword_run_attack_sword_front")) \
		.is_equal({"set": "sword", "anim": "run_attack", "layer": "sword_front"})


func test_rejects_unknown() -> void:
	assert_dict(BUILDER.parse_sheet_name("bow_walk_body")).is_empty()
	assert_dict(BUILDER.parse_sheet_name("unarmed_dance_body")).is_empty()


const FRAMES_DIR := "res://assets/characters/generic_human/frames/"


func test_idle_facing_up_has_no_blank_frames() -> void:
	# The idle-up row has 4 drawn frames in a 12-column sheet; the blank
	# cells made the character vanish when facing away from the camera.
	for set_name in ["unarmed", "sword"]:
		var body: SpriteFrames = load(FRAMES_DIR + set_name + "_body.tres")
		assert_int(body.get_frame_count(&"idle_up")).is_equal(4)
		for anim in body.get_animation_names():
			for i in body.get_frame_count(anim):
				var atlas := body.get_frame_texture(anim, i) as AtlasTexture
				var image := atlas.atlas.get_image().get_region(Rect2i(atlas.region))
				assert_bool(image.is_invisible()).override_failure_message("%s %s frame %d is blank" % [set_name, anim, i]).is_false()


func test_layers_of_a_set_share_frame_counts() -> void:
	for set_name in ["unarmed", "sword"]:
		var body: SpriteFrames = load(FRAMES_DIR + set_name + "_body.tres")
		for layer in ["shadow", "head", "sword_back", "sword_front", "swing", "red"]:
			var path: String = FRAMES_DIR + set_name + "_" + layer + ".tres"
			if not ResourceLoader.exists(path):
				continue
			var frames: SpriteFrames = load(path)
			for anim in frames.get_animation_names():
				if body.has_animation(anim):
					assert_int(frames.get_frame_count(anim)) \
						.override_failure_message("%s_%s %s" % [set_name, layer, anim]) \
						.is_equal(body.get_frame_count(anim))
