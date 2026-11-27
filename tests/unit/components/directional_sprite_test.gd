extends GdUnitTestSuite

const BODY := preload("res://assets/characters/generic_human/frames/unarmed_body.tres")

var _facing: FacingComponent
var _sprite: DirectionalSprite


func before_test() -> void:
	_facing = FacingComponent.new()
	add_child(_facing)
	_sprite = DirectionalSprite.new()
	_sprite.facing = _facing
	_sprite.camera_yaw_override = 0.0
	_sprite.camera_pitch_override = 0.0
	var body := AnimatedSprite3D.new()
	body.sprite_frames = BODY
	var swing := AnimatedSprite3D.new()
	# A layer with art for one state only (like a weapon layer).
	var only_attack := SpriteFrames.new()
	only_attack.add_animation(&"attack_down")
	only_attack.add_frame(&"attack_down", BODY.get_frame_texture(&"idle_down", 0))
	swing.sprite_frames = only_attack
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


func test_level_camera_needs_no_stretch() -> void:
	_sprite.refresh()
	assert_float(_sprite.scale.y).is_equal_approx(1.0, 0.0001)


func test_pitched_camera_stretches_height() -> void:
	_sprite.camera_pitch_override = deg_to_rad(35.0)
	_sprite.refresh()
	assert_float(_sprite.scale.y).is_equal_approx(1.0 / cos(deg_to_rad(35.0)), 0.0001)
	assert_float(_sprite.scale.x).is_equal(1.0)


func test_compensation_can_be_turned_down() -> void:
	_sprite.foreshortening_compensation = 0.0
	assert_float(_sprite.get_height_scale(deg_to_rad(60.0))).is_equal(1.0)
	_sprite.foreshortening_compensation = 0.5
	assert_float(_sprite.get_height_scale(deg_to_rad(60.0))).is_equal_approx(1.5, 0.0001)


func test_pitch_read_from_active_camera() -> void:
	_sprite.camera_pitch_override = null
	var camera := Camera3D.new()
	add_child(camera)
	camera.rotation.x = -deg_to_rad(35.0)
	camera.make_current()
	assert_float(_sprite.get_camera_pitch()).is_equal_approx(deg_to_rad(35.0), 0.0001)
	camera.free()


func test_has_state_checks_any_layer() -> void:
	assert_bool(_sprite.has_state(&"walk")).is_true()
	assert_bool(_sprite.has_state(&"attack")).is_true()
	assert_bool(_sprite.has_state(&"fly")).is_false()


func test_new_state_starts_from_first_frame() -> void:
	_sprite.set_state(&"walk")
	_sprite.refresh()
	var body := _sprite.get_layers()[0]
	body.set_frame_and_progress(3, 0.5)
	_sprite.set_state(&"idle")
	_sprite.refresh()
	assert_int(body.frame).is_equal(0)


func test_view_change_keeps_frame() -> void:
	_sprite.set_state(&"walk")
	_sprite.refresh()
	var body := _sprite.get_layers()[0]
	body.set_frame_and_progress(3, 0.5)
	_sprite.camera_yaw_override = PI / 2.0
	_sprite.refresh()
	assert_str(String(body.animation)).is_equal("walk_left")
	assert_int(body.frame).is_equal(3)


func test_speed_applies_to_layers() -> void:
	_sprite.set_state(&"walk", 0.25)
	_sprite.refresh()
	assert_float(_sprite.get_layers()[0].speed_scale).is_equal(0.25)


func _with_shadow_layer() -> AnimatedSprite3D:
	var shadow := AnimatedSprite3D.new()
	shadow.name = "Shadow"
	shadow.sprite_frames = BODY
	_sprite.add_child(shadow)
	return shadow


func test_cast_mode_uses_shadow_only_twins_and_hides_blob() -> void:
	var shadow := _with_shadow_layer()
	_sprite.shadow_mode = DirectionalSprite.ShadowMode.CAST
	var body := _sprite.get_layers()[0]
	# The visible layer stays a plain transparent sprite that casts nothing.
	assert_int(body.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_int(body.alpha_cut).is_equal(SpriteBase3D.ALPHA_CUT_DISABLED)
	var caster := _sprite.get_caster(body)
	assert_object(caster).is_not_null()
	assert_int(caster.cast_shadow).is_equal(GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
	assert_int(caster.alpha_cut).is_equal(SpriteBase3D.ALPHA_CUT_DISCARD)
	assert_bool(shadow.visible).is_false()
	assert_object(_sprite.get_caster(shadow)).is_null()
	# Twins are not layers.
	assert_int(_sprite.get_layers().size()).is_equal(3)


func test_caster_follows_layer_frame() -> void:
	_sprite.shadow_mode = DirectionalSprite.ShadowMode.CAST
	_sprite.set_state(&"walk")
	_sprite.refresh()
	var body := _sprite.get_layers()[0]
	body.set_frame_and_progress(3, 0.0)
	_sprite.camera_yaw_override = PI / 2.0
	_sprite.refresh()
	var caster := _sprite.get_caster(body)
	assert_str(String(caster.animation)).is_equal(String(body.animation))
	assert_int(caster.frame).is_equal(body.frame)
	assert_object(caster.sprite_frames).is_same(body.sprite_frames)


func test_blob_mode_shows_blob_and_casts_nothing() -> void:
	var shadow := _with_shadow_layer()
	_sprite.shadow_mode = DirectionalSprite.ShadowMode.BLOB
	var body := _sprite.get_layers()[0]
	assert_object(_sprite.get_caster(body)).is_null()
	assert_bool(shadow.visible).is_true()


func test_both_mode() -> void:
	var shadow := _with_shadow_layer()
	_sprite.shadow_mode = DirectionalSprite.ShadowMode.BOTH
	assert_object(_sprite.get_caster(_sprite.get_layers()[0])).is_not_null()
	assert_bool(shadow.visible).is_true()
