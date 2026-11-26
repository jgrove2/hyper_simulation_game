extends GdUnitTestSuite

const BODY := preload("res://assets/characters/generic_human/frames/unarmed_body.tres")
const SWING := preload("res://assets/characters/generic_human/frames/sword_swing.tres")

var _facing: FacingComponent
var _sprite: DirectionalSprite


func before_test() -> void:
	_facing = FacingComponent.new()
	add_child(_facing)
	_sprite = DirectionalSprite.new()
	_sprite.facing = _facing
	_sprite.camera_yaw_override = 0.0
	var body := AnimatedSprite3D.new()
	body.sprite_frames = BODY
	var swing := AnimatedSprite3D.new()
	swing.sprite_frames = SWING
	_sprite.add_child(body)
	_sprite.add_child(swing)
	add_child(_sprite)


func after_test() -> void:
	_sprite.free()
	_facing.free()


func test_animation_name_from_state_and_view() -> void:
	_facing.facing = FacingComponent.Direction.WEST
	_sprite.set_state(&"walk")
	assert_str(String(_sprite.get_animation_name())).is_equal("walk_left")


func test_camera_rotation_changes_view() -> void:
	_facing.facing = FacingComponent.Direction.NORTH
	_sprite.camera_yaw_override = PI / 2.0
	assert_str(String(_sprite.get_animation_name())).is_equal("idle_right")


func test_refresh_plays_on_layers_and_hides_missing() -> void:
	_sprite.set_state(&"walk")
	_sprite.refresh()
	var layers := _sprite.get_layers()
	assert_str(String(layers[0].animation)).is_equal("walk_down")
	assert_bool(layers[0].visible).is_true()
	assert_bool(layers[1].visible).is_false()


func test_real_frames_have_all_views() -> void:
	for anim in ["idle", "walk", "run", "hurt", "death"]:
		for view in ["down", "left", "right", "up"]:
			assert_bool(BODY.has_animation(StringName("%s_%s" % [anim, view]))).is_true()
	assert_int(BODY.get_frame_count(&"walk_down")).is_equal(6)
	assert_int(BODY.get_frame_count(&"idle_down")).is_equal(12)
