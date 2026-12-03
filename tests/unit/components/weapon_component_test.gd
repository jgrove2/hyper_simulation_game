extends GdUnitTestSuite

const FISTS := preload("res://items/weapons/fists.tres")
const SWORD := preload("res://items/weapons/generic_sword.tres")
const SPEAR := preload("res://items/weapons/generic_spear.tres")
const DAGGER := preload("res://items/weapons/generic_dagger.tres")

var _weapon: WeaponComponent
var _stamina: StaminaComponent


func before_test() -> void:
	_stamina = StaminaComponent.new()
	_stamina.max_stamina = 100.0
	add_child(_stamina)
	_stamina.set_physics_process(false)
	_weapon = WeaponComponent.new()
	_weapon.unarmed = FISTS
	_weapon.stamina = _stamina
	_weapon.known_skills = [&"swords", &"spears"]
	add_child(_weapon)


func after_test() -> void:
	_weapon.free()
	_stamina.free()


func test_falls_back_to_unarmed() -> void:
	assert_object(_weapon.get_active_weapon()).is_same(FISTS)


func test_equip_and_unequip() -> void:
	var changes: Array = []
	_weapon.weapon_changed.connect(func(w: WeaponData) -> void: changes.append(w))
	_weapon.equip(SWORD)
	assert_object(_weapon.get_active_weapon()).is_same(SWORD)
	_weapon.unequip()
	assert_object(_weapon.get_active_weapon()).is_same(FISTS)
	assert_array(changes).contains_exactly([SWORD, FISTS])


func test_light_hit_uses_base_stats() -> void:
	_weapon.equip(SPEAR)
	var hit := _weapon.build_hit(WeaponComponent.AttackKind.LIGHT)
	assert_float(hit.amount).is_equal(SPEAR.base_damage)
	assert_int(hit.damage_type).is_equal(DamageType.Kind.PIERCE)
	assert_float(hit.armor_penetration).is_equal(SPEAR.armor_penetration)
	assert_bool(hit.is_heavy).is_false()


func test_heavy_hit_multiplies_damage() -> void:
	_weapon.equip(SWORD)
	var hit := _weapon.build_hit(WeaponComponent.AttackKind.HEAVY)
	assert_float(hit.amount).is_equal_approx(
		SWORD.base_damage * SWORD.heavy_damage_multiplier, 0.001
	)
	assert_bool(hit.is_heavy).is_true()


func test_hit_source_is_wielder() -> void:
	var wielder := auto_free(Node.new()) as Node
	_weapon.wielder = wielder
	assert_object(_weapon.build_hit(WeaponComponent.AttackKind.LIGHT).source).is_same(wielder)


func test_v0_weapons_apply_no_status_effects() -> void:
	for data: WeaponData in [FISTS, SWORD, DAGGER, SPEAR]:
		_weapon.equip(data)
		assert_array(_weapon.build_hit(WeaponComponent.AttackKind.LIGHT).status_effects).is_empty()
		assert_array(_weapon.build_hit(WeaponComponent.AttackKind.HEAVY).status_effects).is_empty()


func test_weapon_without_abilities_has_no_effects() -> void:
	_weapon.equip(SPEAR)
	assert_array(_weapon.build_hit(WeaponComponent.AttackKind.LIGHT).status_effects).is_empty()


func test_custom_ability_can_modify_hit() -> void:
	var weapon := WeaponData.new()
	weapon.base_damage = 10.0
	var ability := ApplyStatusOnHitAbility.new()
	ability.effect = BleedEffectData.new()
	weapon.abilities = [ability, ability]
	_weapon.equip(weapon)
	assert_int(_weapon.build_hit(WeaponComponent.AttackKind.LIGHT).status_effects.size()).is_equal(
		2
	)


func test_stamina_cost_skilled() -> void:
	_weapon.equip(SWORD)
	assert_float(_weapon.get_stamina_cost(WeaponComponent.AttackKind.LIGHT)).is_equal(
		SWORD.light_stamina_cost
	)
	assert_float(_weapon.get_stamina_cost(WeaponComponent.AttackKind.HEAVY)).is_equal(
		SWORD.heavy_stamina_cost
	)


func test_stamina_cost_unskilled_is_higher() -> void:
	_weapon.known_skills = []
	_weapon.equip(SWORD)
	assert_float(_weapon.get_stamina_cost(WeaponComponent.AttackKind.LIGHT)).is_equal(
		SWORD.light_stamina_cost * SWORD.unskilled_stamina_multiplier
	)


func test_fists_need_no_skill() -> void:
	_weapon.known_skills = []
	assert_float(_weapon.get_stamina_cost(WeaponComponent.AttackKind.LIGHT)).is_equal(
		FISTS.light_stamina_cost
	)


func test_perform_attack_spends_stamina() -> void:
	_weapon.equip(SWORD)
	var hit := _weapon.perform_attack(WeaponComponent.AttackKind.LIGHT)
	assert_float(_stamina.current_stamina).is_equal(100.0 - SWORD.light_stamina_cost)
	assert_float(hit.amount).is_equal(SWORD.base_damage)


func test_exhausted_attack_hits_for_less() -> void:
	_weapon.equip(SWORD)
	_stamina.try_spend(95.0)
	var hit := _weapon.perform_attack(WeaponComponent.AttackKind.LIGHT)
	assert_bool(_stamina.is_exhausted()).is_true()
	assert_float(_stamina.current_stamina).is_equal(0.0)
	assert_float(hit.amount).is_equal_approx(
		SWORD.base_damage * _stamina.exhausted_damage_multiplier, 0.001
	)


func test_no_weapon_and_no_unarmed_returns_null() -> void:
	_weapon.unarmed = null
	assert_object(_weapon.perform_attack(WeaponComponent.AttackKind.LIGHT)).is_null()


func test_heavy_hit_scales_with_charge() -> void:
	_weapon.equip(SWORD)
	var low := _weapon.build_hit(WeaponComponent.AttackKind.HEAVY, 0.0)
	var mid := _weapon.build_hit(WeaponComponent.AttackKind.HEAVY, 0.5)
	var full := _weapon.build_hit(WeaponComponent.AttackKind.HEAVY, 1.0)
	var bonus := SWORD.heavy_damage_multiplier - 1.0
	assert_float(low.amount).is_equal_approx(
		SWORD.base_damage * (1.0 + bonus * SWORD.heavy_min_power), 0.001
	)
	assert_float(full.amount).is_equal_approx(
		SWORD.base_damage * SWORD.heavy_damage_multiplier, 0.001
	)
	assert_float(mid.amount).is_between(low.amount, full.amount)
	assert_float(low.knockback).is_less(full.knockback)
	assert_float(full.knockback).is_equal_approx(SWORD.heavy_knockback, 0.001)
	# Light hits ignore charge.
	assert_float(_weapon.build_hit(WeaponComponent.AttackKind.LIGHT, 0.0).amount).is_equal_approx(
		SWORD.base_damage, 0.001
	)
