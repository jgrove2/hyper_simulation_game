extends GdUnitTestSuite
## DamageCalculator: armor, penetration and stun flags.


func _hit(amount: float, penetration: float = 0.0) -> HitData:
	var hit := HitData.new()
	hit.amount = amount
	hit.armor_penetration = penetration
	return hit


func test_no_armor_deals_full_damage() -> void:
	assert_float(DamageCalculator.resolve(_hit(20.0), 0.0)).is_equal(20.0)


func test_armor_reduces_damage() -> void:
	assert_float(DamageCalculator.resolve(_hit(20.0), 5.0)).is_equal(15.0)


func test_penetration_ignores_armor() -> void:
	assert_float(DamageCalculator.resolve(_hit(20.0, 3.0), 5.0)).is_equal(18.0)


func test_penetration_above_armor_does_not_add_damage() -> void:
	assert_float(DamageCalculator.resolve(_hit(20.0, 10.0), 5.0)).is_equal(20.0)


func test_damage_never_negative() -> void:
	assert_float(DamageCalculator.resolve(_hit(5.0), 50.0)).is_equal(0.0)


func test_hit_stun_flag() -> void:
	var hit := _hit(10.0)
	assert_bool(hit.causes_stun()).is_false()
	hit.stun_duration = 0.5
	assert_bool(hit.causes_stun()).is_true()


func test_damage_type_display_name() -> void:
	assert_str(DamageType.get_display_name(DamageType.Kind.PIERCE)).is_equal("Pierce")
