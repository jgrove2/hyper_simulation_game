extends GdUnitTestSuite
## Attacker WeaponComponent -> HitData -> target HurtboxComponent ->
## HealthComponent + StatusEffectComponent, wired like a real entity.

const SWORD := preload("res://items/weapons/generic_sword.tres")
const SPEAR := preload("res://items/weapons/generic_spear.tres")

var _attacker: Node
var _target: Node


func before_test() -> void:
	_attacker = _make_entity("Attacker")
	_target = _make_entity("Target")
	add_child(_attacker)
	add_child(_target)


func after_test() -> void:
	_attacker.free()
	_target.free()


func _make_entity(entity_name: String) -> Node:
	var root := Node3D.new()
	root.name = entity_name
	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.injury_ratio = 0.0
	var stamina := StaminaComponent.new()
	stamina.name = "StaminaComponent"
	var effects := StatusEffectComponent.new()
	effects.name = "StatusEffectComponent"
	effects.health = health
	var weapon := WeaponComponent.new()
	weapon.name = "WeaponComponent"
	weapon.stamina = stamina
	weapon.wielder = root
	weapon.known_skills = [&"swords", &"spears"]
	var hurtbox := HurtboxComponent.new()
	hurtbox.name = "HurtboxComponent"
	hurtbox.health = health
	hurtbox.status_effects = effects
	for child: Node in [health, stamina, effects, weapon, hurtbox]:
		root.add_child(child)
		child.set_physics_process(false)
	return root


func _c(entity: Node, component: String) -> Node:
	return entity.get_node(component)


func test_sword_hit_damages_and_bleeds_target() -> void:
	var weapon := _c(_attacker, "WeaponComponent") as WeaponComponent
	var hurtbox := _c(_target, "HurtboxComponent") as HurtboxComponent
	var health := _c(_target, "HealthComponent") as HealthComponent
	var effects := _c(_target, "StatusEffectComponent") as StatusEffectComponent
	weapon.equip(SWORD)

	hurtbox.receive_hit(weapon.perform_attack(WeaponComponent.AttackKind.LIGHT))
	assert_float(health.current_health).is_equal(100.0 - SWORD.base_damage)
	assert_bool(effects.has_effect(&"bleed")).is_true()

	var bleed := SWORD.abilities[0].effect as BleedEffectData
	for i in 20:
		effects.tick(1.0)
	assert_float(health.current_health).is_equal_approx(100.0 - SWORD.base_damage - bleed.total_damage, 0.001)
	assert_bool(effects.has_effect(&"bleed")).is_false()


func test_hit_source_is_attacker() -> void:
	var weapon := _c(_attacker, "WeaponComponent") as WeaponComponent
	var hurtbox := _c(_target, "HurtboxComponent") as HurtboxComponent
	weapon.equip(SWORD)
	var sources: Array[Node] = []
	hurtbox.hit_received.connect(func(hit: HitData, _d: float) -> void: sources.append(hit.source))
	hurtbox.receive_hit(weapon.perform_attack(WeaponComponent.AttackKind.LIGHT))
	assert_object(sources[0]).is_same(_attacker)


func test_spear_pierces_armor() -> void:
	var weapon := _c(_attacker, "WeaponComponent") as WeaponComponent
	var hurtbox := _c(_target, "HurtboxComponent") as HurtboxComponent
	var health := _c(_target, "HealthComponent") as HealthComponent
	hurtbox.armor = 8.0
	weapon.equip(SPEAR)
	hurtbox.receive_hit(weapon.perform_attack(WeaponComponent.AttackKind.LIGHT))
	var expected := SPEAR.base_damage - (8.0 - SPEAR.armor_penetration)
	assert_float(health.current_health).is_equal_approx(100.0 - expected, 0.001)


func test_attacks_until_death() -> void:
	var weapon := _c(_attacker, "WeaponComponent") as WeaponComponent
	var hurtbox := _c(_target, "HurtboxComponent") as HurtboxComponent
	var health := _c(_target, "HealthComponent") as HealthComponent
	var effects := _c(_target, "StatusEffectComponent") as StatusEffectComponent
	weapon.equip(SWORD)
	var deaths := [0]
	health.died.connect(func() -> void: deaths[0] += 1)
	for i in 20:
		hurtbox.receive_hit(weapon.perform_attack(WeaponComponent.AttackKind.HEAVY))
	assert_bool(health.is_dead()).is_true()
	assert_int(deaths[0]).is_equal(1)
	assert_bool(effects.has_effect(&"bleed")).is_false()
