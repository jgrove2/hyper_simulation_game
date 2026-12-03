class_name PlayerHud
extends CanvasLayer
## v0 HUD: the player's health and stamina as two bars in the bottom-left.
##
## Point [method bind] at a Creature (or set [member health] and
## [member stamina] directly) and the bars follow the components' signals.
##   - Health: red fill, a pale "chip" that lingers on recent damage and
##     drains after [member chip_delay], and a dark block on the right for
##     lasting injury (the part of the bar healing can't reach).
##   - Stamina: yellow fill that turns dull orange and pulses while the owner
##     is exhausted.
## Each bar shows "current / max" over it. The HUD ignores the mouse.

## Seconds the damage chip waits before it drains.
@export var chip_delay: float = 0.5
## Share of max health the chip drains per second.
@export var chip_drain_per_second: float = 0.6
@export var bar_size: Vector2 = Vector2(260, 18)

@export var health: HealthComponent:
	set(value):
		_disconnect_health()
		health = value
		if is_node_ready():
			_connect_health()
@export var stamina: StaminaComponent:
	set(value):
		_disconnect_stamina()
		stamina = value
		if is_node_ready():
			_connect_stamina()

const HEALTH_COLOR := Color(0.78, 0.16, 0.16)
const CHIP_COLOR := Color(0.95, 0.8, 0.6)
const INJURY_COLOR := Color(0.22, 0.12, 0.16)
const STAMINA_COLOR := Color(0.9, 0.78, 0.2)
const EXHAUSTED_COLOR := Color(0.7, 0.42, 0.18)
const BACK_COLOR := Color(0.08, 0.08, 0.1, 0.85)

var health_fill: ColorRect
var health_chip: ColorRect
var health_injury: ColorRect
var health_label: Label
var stamina_fill: ColorRect
var stamina_label: Label

## Chip ratio shown now (0..1 of max health).
var chip_ratio: float = 1.0
var _chip_wait: float = 0.0
var _pulse_time: float = 0.0


func _ready() -> void:
	layer = 1
	_build()
	_connect_health()
	_connect_stamina()


## Shows [param creature]'s health and stamina.
func bind(creature: Creature) -> void:
	health = creature.health
	stamina = creature.stamina


func _process(delta: float) -> void:
	_update_chip(delta)
	_update_pulse(delta)


func get_health_ratio() -> float:
	return health_fill.anchor_right


func get_injury_ratio() -> float:
	return 1.0 - health_injury.anchor_left


func get_stamina_ratio() -> float:
	return stamina_fill.anchor_right


# --- building -------------------------------------------------------------

func _build() -> void:
	var root := MarginContainer.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	root.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for side in ["left", "bottom"]:
		root.add_theme_constant_override("margin_" + side, 20)
	add_child(root)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override(&"separation", 6)
	root.add_child(column)

	var health_bar := _make_bar("HealthBar")
	column.add_child(health_bar)
	health_chip = _make_fill(health_bar, "Chip", CHIP_COLOR)
	health_fill = _make_fill(health_bar, "Fill", HEALTH_COLOR)
	health_injury = _make_fill(health_bar, "Injury", INJURY_COLOR)
	health_injury.anchor_left = 1.0
	health_injury.anchor_right = 1.0
	health_label = _make_label(health_bar)

	var stamina_bar := _make_bar("StaminaBar")
	stamina_bar.custom_minimum_size.y = bar_size.y * 0.7
	column.add_child(stamina_bar)
	stamina_fill = _make_fill(stamina_bar, "Fill", STAMINA_COLOR)
	stamina_label = _make_label(stamina_bar)
	stamina_label.add_theme_font_size_override(&"font_size", 10)


func _make_bar(bar_name: String) -> ColorRect:
	var bar := ColorRect.new()
	bar.name = bar_name
	bar.color = BACK_COLOR
	bar.custom_minimum_size = bar_size
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


func _make_fill(bar: Control, fill_name: String, color: Color) -> ColorRect:
	var fill := ColorRect.new()
	fill.name = fill_name
	fill.color = color
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_bottom = 1.0
	fill.anchor_right = 1.0
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		fill.set_offset(side, 0.0)
	bar.add_child(fill)
	return fill


func _make_label(bar: Control) -> Label:
	var label := Label.new()
	label.name = "Value"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", 12)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 4)
	bar.add_child(label)
	return label


# --- health ---------------------------------------------------------------

func _connect_health() -> void:
	if health == null:
		return
	health.health_changed.connect(_on_health_changed)
	health.lasting_injury_changed.connect(_on_injury_changed)
	_on_health_changed(health.current_health, health.max_health)
	_on_injury_changed(health.lasting_injury)
	chip_ratio = get_health_ratio()
	_apply_chip()


func _disconnect_health() -> void:
	if health == null:
		return
	if health.health_changed.is_connected(_on_health_changed):
		health.health_changed.disconnect(_on_health_changed)
	if health.lasting_injury_changed.is_connected(_on_injury_changed):
		health.lasting_injury_changed.disconnect(_on_injury_changed)


func _on_health_changed(current: float, maximum: float) -> void:
	if health_fill == null:
		return
	var ratio := clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0
	if ratio < get_health_ratio():
		_chip_wait = chip_delay
	health_fill.anchor_right = ratio
	if ratio > chip_ratio:
		chip_ratio = ratio
		_apply_chip()
	health_label.text = "%d / %d" % [ceili(current), roundi(maximum)]


func _on_injury_changed(injury: float) -> void:
	if health_injury == null or health == null:
		return
	var ratio := clampf(injury / health.max_health, 0.0, 1.0) if health.max_health > 0.0 else 0.0
	health_injury.anchor_left = 1.0 - ratio


func _update_chip(delta: float) -> void:
	if health_fill == null or chip_ratio <= get_health_ratio():
		return
	if _chip_wait > 0.0:
		_chip_wait = maxf(_chip_wait - delta, 0.0)
		return
	chip_ratio = maxf(chip_ratio - chip_drain_per_second * delta, get_health_ratio())
	_apply_chip()


func _apply_chip() -> void:
	health_chip.anchor_right = chip_ratio


# --- stamina --------------------------------------------------------------

func _connect_stamina() -> void:
	if stamina == null:
		return
	stamina.stamina_changed.connect(_on_stamina_changed)
	stamina.exhausted.connect(_update_stamina_color)
	stamina.recovered.connect(_update_stamina_color)
	_on_stamina_changed(stamina.current_stamina, stamina.max_stamina)
	_update_stamina_color()


func _disconnect_stamina() -> void:
	if stamina == null:
		return
	if stamina.stamina_changed.is_connected(_on_stamina_changed):
		stamina.stamina_changed.disconnect(_on_stamina_changed)
	if stamina.exhausted.is_connected(_update_stamina_color):
		stamina.exhausted.disconnect(_update_stamina_color)
	if stamina.recovered.is_connected(_update_stamina_color):
		stamina.recovered.disconnect(_update_stamina_color)


func _on_stamina_changed(current: float, maximum: float) -> void:
	if stamina_fill == null:
		return
	stamina_fill.anchor_right = clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0
	stamina_label.text = "%d / %d" % [floori(current), roundi(maximum)]


func is_showing_exhausted() -> bool:
	return stamina_fill.color.is_equal_approx(EXHAUSTED_COLOR)


func _update_stamina_color() -> void:
	if stamina_fill == null:
		return
	var tired := stamina != null and stamina.is_exhausted()
	stamina_fill.color = EXHAUSTED_COLOR if tired else STAMINA_COLOR
	if not tired:
		stamina_fill.modulate.a = 1.0
		_pulse_time = 0.0


func _update_pulse(delta: float) -> void:
	if stamina == null or stamina_fill == null or not stamina.is_exhausted():
		return
	_pulse_time += delta
	stamina_fill.modulate.a = 0.55 + 0.45 * (0.5 + 0.5 * cos(_pulse_time * TAU * 2.0))
