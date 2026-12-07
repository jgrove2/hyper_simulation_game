extends GdUnitTestSuite
## SlashEffectComponent driven by a real MeleeAttackComponent.

const SWORD := preload("res://items/weapons/generic_sword.tres")
const FISTS := preload("res://items/weapons/fists.tres")
const STEP := 1.0 / 60.0

var _root: Node3D
var _attack: MeleeAttackComponent
var _weapon: WeaponComponent
var _facing: FacingComponent
var _effect: SlashEffectComponent


func before_test() -> void:
	_root = Node3D.new()
	add_child(_root)
	_weapon = WeaponComponent.new()
	_weapon.unarmed = FISTS
	_weapon.known_skills = [&"swords"]
	_weapon.equip(SWORD)
	_facing = FacingComponent.new()
	_attack = MeleeAttackComponent.new()
	_attack.weapon = _weapon
	_attack.facing = _facing
	_effect = SlashEffectComponent.new()
	_effect.attack = _attack
	_effect.weapon = _weapon
	_effect.facing = _facing
	for child: Node in [_weapon, _facing, _attack, _effect]:
		_root.add_child(child)
	_effect.set_process(false)


func after_test() -> void:
	_root.free()


## Steps attack and effect together for [param seconds].
func _run(held: bool, seconds: float) -> void:
	for i in int(ceil(seconds / STEP)):
		_attack.update(held, STEP)
		if _effect.active:
			_effect.advance(STEP)


func _light() -> void:
	_attack.update(true, STEP)
	_attack.update(false, STEP)


func _heavy() -> void:
	_run(true, _attack.hold_threshold + 3 * STEP)


func test_sword_has_tinted_slash_data_and_fists_none() -> void:
	assert_object(SWORD.slash_effect).is_not_null()
	assert_object(FISTS.slash_effect).is_null()
	var dagger: WeaponData = load("res://items/weapons/generic_dagger.tres")
	assert_bool(dagger.slash_effect.color != SWORD.slash_effect.color).is_true()


func test_sector_mesh_fits_the_hit_area() -> void:
	var mesh := _effect.get_sector_mesh(0.3, 1.4, 120.0)
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_int(vertices.size()).is_equal((_effect.segments + 1) * 2)
	for v in vertices:
		assert_float(v.y).is_equal(0.0)
		assert_float(Vector2(v.x, v.z).length()).is_between(0.3 - 0.001, 1.4 + 0.001)
		assert_float(rad_to_deg(Vector3.FORWARD.angle_to(v))).is_less_equal(60.001)
	assert_object(_effect.get_sector_mesh(0.3, 1.4, 120.0)).is_same(mesh)


func test_turns_to_locked_aim_and_ignores_later_aim() -> void:
	_facing.aim_vector = Vector3.RIGHT
	_light()
	assert_float(_effect.rotation.y).is_equal_approx(FacingComponent.yaw_of(Vector3.RIGHT), 0.001)
	assert_float(_effect.position.y).is_equal_approx(SWORD.slash_effect.height, 0.0001)
	assert_float(_effect.position.y).is_greater(0.05)
	_facing.aim_vector = Vector3.BACK
	_run(false, 0.05)
	assert_float(_effect.rotation.y).is_equal_approx(FacingComponent.yaw_of(Vector3.RIGHT), 0.001)
	assert_object(_effect.sweep.mesh).is_same(
		_effect.get_sector_mesh(
			SWORD.slash_effect.inner_radius, SWORD.hit_radius, SWORD.hit_arc_degrees
		)
	)


func test_light_sweep_is_half_done_on_the_strike_then_fades() -> void:
	var struck_progress := []
	_attack.struck.connect(
		func(_k: WeaponComponent.AttackKind, _t: Array[HurtboxComponent]) -> void:
			struck_progress.append(_effect.get_sweep_progress())
	)
	_light()
	assert_bool(_effect.active).is_true()
	assert_float(_effect.get_sweep_progress()).is_equal(0.0)
	assert_bool(_effect.telegraph.visible).is_false()
	_run(false, SWORD.light_strike_time + STEP)
	assert_int(struck_progress.size()).is_equal(1)
	assert_float(struck_progress[0]).is_between(0.4, 0.65)
	assert_bool(_effect.sweep.visible).is_true()
	_run(false, SWORD.slash_effect.sweep_time + SWORD.slash_effect.fade_time + 2 * STEP)
	assert_bool(_effect.sweep.visible).is_false()
	assert_bool(_effect.active).is_false()


func _band() -> float:
	return (_effect.sweep.material_override as ShaderMaterial).get_shader_parameter(&"band_width")


func test_heavy_telegraph_fills_with_charge_and_waits_for_release() -> void:
	_heavy()
	assert_bool(_effect.heavy).is_true()
	assert_bool(_effect.telegraph.visible).is_true()
	assert_bool(_effect.sweep.visible).is_false()
	_run(true, SWORD.heavy_charge_time * 0.5)
	assert_float(_effect.get_telegraph_progress()).is_between(0.3, 0.7)
	# Held well past max charge: still waiting, telegraph full.
	_run(true, SWORD.heavy_charge_time * 3.0)
	assert_float(_effect.get_telegraph_progress()).is_equal(1.0)
	assert_bool(_effect.telegraph.visible).is_true()
	assert_bool(_effect.sweep.visible).is_false()
	# Let go: the swing (heavy_release_time), then the strike.
	_run(false, STEP + SWORD.heavy_release_time)
	assert_bool(_effect.telegraph.visible).is_false()
	assert_bool(_effect.sweep.visible).is_true()
	assert_float(_effect.get_sweep_progress()).is_greater_equal(0.5)
	assert_float(_band()).is_equal_approx(SWORD.slash_effect.get_band_width(true, 1.0), 0.001)
	assert_float(_band()).is_greater(SWORD.slash_effect.band_width)


func test_early_heavy_release_sweeps_narrower() -> void:
	_heavy()
	_run(false, STEP + SWORD.heavy_release_time)
	assert_bool(_effect.sweep.visible).is_true()
	assert_float(_band()).is_less(SWORD.slash_effect.get_band_width(true, 1.0))


func test_light_has_no_telegraph_colour_light_tint() -> void:
	_light()
	var color: Color = (_effect.sweep.material_override as ShaderMaterial).get_shader_parameter(
		&"color"
	)
	assert_bool(color.is_equal_approx(SWORD.slash_effect.color)).is_true()


func test_cancel_hides_at_once() -> void:
	_heavy()
	_attack.cancel()
	assert_bool(_effect.active).is_false()
	assert_bool(_effect.telegraph.visible).is_false()
	assert_bool(_effect.sweep.visible).is_false()


func test_fists_draw_nothing() -> void:
	_weapon.unequip()
	_light()
	_run(false, 0.2)
	assert_bool(_effect.active).is_false()
	assert_bool(_effect.sweep.visible).is_false()


func test_strike_flattens_grass_in_the_hit_area() -> void:
	var grass := GrassField.new()
	grass.size = Vector2(10, 10)
	grass.blades_per_square_metre = 1.0
	grass.set_physics_process(false)
	_root.add_child(grass)
	_facing.aim_vector = Vector3.FORWARD
	_light()
	_run(false, SWORD.light_strike_time + STEP)
	assert_float(grass.get_trample_at(Vector3(0, 0, -1.0))).is_greater(0.5)
	assert_float(grass.get_trample_at(Vector3(0, 0, 1.0))).is_equal(0.0)
	assert_float(grass.get_trample_at(Vector3(0, 0, -3.0))).is_equal(0.0)
