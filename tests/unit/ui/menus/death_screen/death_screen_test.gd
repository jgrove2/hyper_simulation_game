extends GdUnitTestSuite
## The death screen: shown on death (after the ragdoll settles) and its buttons.

const DEATH_SCREEN := preload("res://ui/menus/death_screen/death_screen.tscn")
const PAUSE_MENU := preload("res://ui/menus/pause_menu/pause_menu.tscn")

var _death: DeathScreen
var _pause: PauseMenu
var _health: HealthComponent


func before_test() -> void:
	_health = HealthComponent.new()
	add_child(_health)
	_pause = PAUSE_MENU.instantiate()
	_pause.use_router = false
	add_child(_pause)
	_death = DEATH_SCREEN.instantiate()
	_death.use_router = false
	_death.health = _health
	_death.pause_menu = _pause
	add_child(_death)


func after_test() -> void:
	_death.free()
	_pause.free()
	_health.free()
	get_tree().paused = false


func test_starts_hidden() -> void:
	assert_bool(_death.visible).is_false()


func test_shows_when_health_dies() -> void:
	_health.take_damage(1000.0)
	assert_bool(_death.visible).is_true()
	assert_bool(get_tree().paused).is_true()


func test_closes_and_blocks_pause_menu() -> void:
	_pause.open()
	_death.show_screen()
	assert_bool(_pause.is_open()).is_false()
	assert_bool(_pause.can_pause).is_false()


func test_buttons_emit() -> void:
	var events: Array[String] = []
	_death.retry_pressed.connect(func() -> void: events.append("retry"))
	_death.main_menu_pressed.connect(func() -> void: events.append("menu"))
	_death.retry_button.pressed.emit()
	_death.main_menu_button.pressed.emit()
	assert_array(events).contains_exactly(["retry", "menu"])


func test_retry_reloads_current_map() -> void:
	SceneRouter.navigation_enabled = false
	var zoo := preload("res://worlds/maps/game_zoo.tres")
	SceneRouter.goto_map(zoo)
	SceneRouter.last_requested_path = ""
	var routed := DEATH_SCREEN.instantiate() as DeathScreen
	add_child(routed)
	routed.retry_button.pressed.emit()
	assert_str(SceneRouter.last_requested_path).is_equal(SceneRouter.GAME_PATH)
	assert_object(SceneRouter.current_map).is_same(zoo)
	routed.free()
	SceneRouter.current_map = null
	SceneRouter.navigation_enabled = true


func test_waits_for_the_ragdoll_at_most_max_wait() -> void:
	var ragdoll: RagdollComponent = auto_free(RagdollComponent.new())
	_death.ragdoll = ragdoll
	_health.take_damage(1000.0)
	assert_bool(_death.visible).is_false()
	assert_bool(get_tree().paused).is_false()
	_death._process(1.0)
	assert_bool(_death.visible).is_false()
	_death._process(1.1)
	assert_bool(_death.visible).is_true()
	assert_bool(get_tree().paused).is_true()


func test_shows_as_soon_as_the_ragdoll_settles() -> void:
	var ragdoll: RagdollComponent = auto_free(RagdollComponent.new())
	_death.ragdoll = ragdoll
	_health.take_damage(1000.0)
	_death._process(0.1)
	assert_bool(_death.visible).is_false()
	ragdoll._settled = true
	_death._process(0.1)
	assert_bool(_death.visible).is_true()
