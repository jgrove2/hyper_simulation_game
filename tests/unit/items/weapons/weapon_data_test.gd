extends GdUnitTestSuite
## Every weapon item in the game: one with a model has it where the hand and
## the holster read it (WeaponData.model_scene). ItemData.model is only the
## model lying on the ground or on a rack; set alone, the weapon is
## invisible once equipped.

const WEAPON_DIR := "res://items/weapons"


func _weapons() -> Array[WeaponData]:
	var found: Array[WeaponData] = []
	for file in ResourceLoader.list_directory(WEAPON_DIR):
		if file.ends_with(".tres"):
			var weapon := load(WEAPON_DIR.path_join(file)) as WeaponData
			if weapon != null:
				found.append(weapon)
	return found


func test_finds_the_weapons() -> void:
	var ids: Array[StringName] = []
	for weapon in _weapons():
		ids.append(weapon.id)
	assert_array(ids).contains([&"fists", &"generic_sword", &"generic_dagger", &"generic_spear"])


func test_every_weapon_with_a_model_shows_it_when_equipped() -> void:
	for weapon in _weapons():
		if weapon.model != null:
			assert_object(weapon.model_scene).override_failure_message(
				"%s sets only the ground model (model), not model_scene: nothing shows in the hand or on the body"
				% weapon.id
			).is_not_null()


func test_only_fists_have_no_model() -> void:
	for weapon in _weapons():
		if weapon.id != &"fists":
			assert_object(weapon.model_scene).override_failure_message(
				"%s has no model_scene" % weapon.id
			).is_not_null()


func test_spear_blade_is_its_head() -> void:
	var spear: WeaponData = load(WEAPON_DIR.path_join("generic_spear.tres"))
	var model := spear.model_scene.instantiate() as Node3D
	var top := WeaponVisualComponent.mesh_extent(model).end.y
	model.free()
	assert_float(spear.blade_start).is_between(top - 0.4, top - 0.15)
