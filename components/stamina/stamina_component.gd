class_name StaminaComponent
extends Node
## Stamina pool that gates actions (attacks, blocks, parries, dodges).
##
## Shared by the player and enemies. When stamina hits zero the owner is
## "exhausted": movement, attack speed and attack damage read the
## exhausted_* multipliers below until stamina climbs back past
## [member recover_threshold]. Regeneration pauses for [member regen_delay]
## seconds after any spend or drain.

signal stamina_changed(current: float, maximum: float)
signal exhausted
signal recovered

@export var max_stamina: float = 100.0
## Stamina regained per second once the regen delay has passed.
@export var regen_per_second: float = 20.0
## Seconds after spending before regen starts again.
@export var regen_delay: float = 0.8
## Share of max stamina needed to leave the exhausted state.
@export_range(0.0, 1.0, 0.01) var recover_threshold: float = 0.25

@export_group("Exhausted penalties")
@export_range(0.0, 1.0, 0.01) var exhausted_move_multiplier: float = 0.4
@export_range(0.0, 1.0, 0.01) var exhausted_attack_speed_multiplier: float = 0.6
@export_range(0.0, 1.0, 0.01) var exhausted_damage_multiplier: float = 0.5

var current_stamina: float = 0.0
## Multiplies regen; food and skills can raise it.
var regen_multiplier: float = 1.0
## Multiplies regen for carried weight; InventoryComponent lowers it when
## the load is over capacity. Kept apart so food and load don't fight.
var load_regen_multiplier: float = 1.0

var _is_exhausted: bool = false
var _regen_cooldown: float = 0.0


func _ready() -> void:
	reset()


func _physics_process(delta: float) -> void:
	tick(delta)


func reset() -> void:
	current_stamina = max_stamina
	_regen_cooldown = 0.0
	_set_exhausted(false)
	stamina_changed.emit(current_stamina, max_stamina)


func is_exhausted() -> bool:
	return _is_exhausted


func can_afford(cost: float) -> bool:
	return not _is_exhausted and current_stamina >= cost


## Spends stamina only if the full cost is available. Use for optional
## actions (attack, dodge). Returns whether the stamina was spent.
func try_spend(cost: float) -> bool:
	if not can_afford(cost):
		return false
	_remove(cost)
	return true


## Forcibly removes stamina, e.g. a blocked hit landing on a shield.
## Returns the part of [param amount] that stamina could not cover, so the
## caller can turn it into health damage.
func drain(amount: float) -> float:
	if amount <= 0.0:
		return 0.0
	var covered := minf(amount, current_stamina)
	_remove(covered)
	if covered < amount:
		_set_exhausted(true)
	return amount - covered


## Adds stamina directly (food, potions). Ignores the regen delay.
func restore(amount: float) -> void:
	if amount <= 0.0:
		return
	_set_current(current_stamina + amount)


## Advances regeneration. Called from _physics_process; tests call it directly.
func tick(delta: float) -> void:
	if _regen_cooldown > 0.0:
		_regen_cooldown = maxf(_regen_cooldown - delta, 0.0)
		return
	if current_stamina < max_stamina:
		_set_current(
			current_stamina + regen_per_second * regen_multiplier * load_regen_multiplier * delta
		)


func get_move_multiplier() -> float:
	return exhausted_move_multiplier if _is_exhausted else 1.0


func get_attack_speed_multiplier() -> float:
	return exhausted_attack_speed_multiplier if _is_exhausted else 1.0


func get_damage_multiplier() -> float:
	return exhausted_damage_multiplier if _is_exhausted else 1.0


func _remove(amount: float) -> void:
	_regen_cooldown = regen_delay
	_set_current(current_stamina - amount)


func _set_current(value: float) -> void:
	var clamped := clampf(value, 0.0, max_stamina)
	if is_equal_approx(clamped, current_stamina):
		current_stamina = clamped
		return
	current_stamina = clamped
	stamina_changed.emit(current_stamina, max_stamina)
	if current_stamina <= 0.0:
		_set_exhausted(true)
	elif _is_exhausted and current_stamina >= max_stamina * recover_threshold:
		_set_exhausted(false)


func _set_exhausted(value: bool) -> void:
	if value == _is_exhausted:
		return
	_is_exhausted = value
	if value:
		exhausted.emit()
	else:
		recovered.emit()
