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
