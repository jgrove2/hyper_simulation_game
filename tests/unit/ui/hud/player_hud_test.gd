extends GdUnitTestSuite
## The player HUD: health with its chip and lasting injury, and stamina.

const HUD := preload("res://ui/hud/player_hud.tscn")
const PLAYER := preload("res://entities/characters/player/player.tres")

var _hud: PlayerHud
var _health: HealthComponent
var _stamina: StaminaComponent


func before_test() -> void:
	_health = HealthComponent.new()
	add_child(_health)
	_stamina = StaminaComponent.new()
	_stamina.regen_per_second = 0.0
	add_child(_stamina)
	_hud = HUD.instantiate() as PlayerHud
	_hud.health = _health
	_hud.stamina = _stamina
	add_child(_hud)


func after_test() -> void:
	_hud.free()
	_stamina.free()
	_health.free()


func test_starts_full() -> void:
	assert_float(_hud.get_health_ratio()).is_equal_approx(1.0, 0.001)
	assert_float(_hud.get_stamina_ratio()).is_equal_approx(1.0, 0.001)
	assert_str(_hud.health_label.text).is_equal("100 / 100")
	assert_str(_hud.stamina_label.text).is_equal("100 / 100")


func test_health_bar_follows_damage_and_heal() -> void:
	_health.take_damage(30.0)
	assert_float(_hud.get_health_ratio()).is_equal_approx(0.7, 0.001)
	assert_str(_hud.health_label.text).is_equal("70 / 100")
	_health.heal(10.0)
	assert_float(_hud.get_health_ratio()).is_equal_approx(0.8, 0.001)


func test_chip_lingers_then_drains() -> void:
	_health.take_damage(40.0)
	assert_float(_hud.chip_ratio).is_equal_approx(1.0, 0.001)
	_hud._process(_hud.chip_delay * 0.5)
	assert_float(_hud.chip_ratio).is_equal_approx(1.0, 0.001)
	for i in 60:
		_hud._process(0.05)
	assert_float(_hud.chip_ratio).is_equal_approx(0.6, 0.001)


func test_chip_snaps_up_on_heal() -> void:
	_health.take_damage(40.0)
	for i in 60:
		_hud._process(0.05)
	_health.reset()
	assert_float(_hud.chip_ratio).is_equal_approx(1.0, 0.001)


func test_lasting_injury_block() -> void:
	assert_float(_hud.get_injury_ratio()).is_equal_approx(0.0, 0.001)
	_health.take_damage(60.0)
	_health.take_damage(20.0)
	assert_float(_hud.get_injury_ratio()).is_equal_approx(
		_health.lasting_injury / _health.max_health, 0.001
	)
	assert_float(_hud.get_injury_ratio()).is_greater(0.0)
	_health.cure_injury()
	assert_float(_hud.get_injury_ratio()).is_equal_approx(0.0, 0.001)


func test_stamina_bar_follows_spend() -> void:
	_stamina.try_spend(25.0)
	assert_float(_hud.get_stamina_ratio()).is_equal_approx(0.75, 0.001)
	assert_str(_hud.stamina_label.text).is_equal("75 / 100")


func test_exhausted_changes_color_and_recovers() -> void:
	assert_bool(_hud.is_showing_exhausted()).is_false()
	_stamina.drain(200.0)
	assert_float(_hud.get_stamina_ratio()).is_equal_approx(0.0, 0.001)
	assert_bool(_hud.is_showing_exhausted()).is_true()
	_stamina.restore(50.0)
	assert_bool(_hud.is_showing_exhausted()).is_false()
	assert_float(_hud.stamina_fill.modulate.a).is_equal_approx(1.0, 0.001)


func test_rebinding_drops_old_components() -> void:
	var other := HealthComponent.new()
	add_child(other)
	_hud.health = other
	_health.take_damage(50.0)
	assert_float(_hud.get_health_ratio()).is_equal_approx(1.0, 0.001)
	other.take_damage(10.0)
	assert_float(_hud.get_health_ratio()).is_equal_approx(0.9, 0.001)
	_hud.health = _health
	assert_float(_hud.get_health_ratio()).is_equal_approx(0.5, 0.001)
	other.free()


func test_bind_to_player() -> void:
	var world := Node3D.new()
	add_child(world)
	var player := PLAYER.instantiate() as VoidCreature
	world.add_child(player)
	_hud.bind(player)
	player.health.take_damage(player.health.max_health * 0.25)
	assert_float(_hud.get_health_ratio()).is_equal_approx(0.75, 0.001)
	_hud.health = _health
	_hud.stamina = _stamina
	world.free()
