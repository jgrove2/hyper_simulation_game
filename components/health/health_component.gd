class_name HealthComponent
extends Node
## Hit points for any entity (player, wolf, human).
##
## Shared by the player and every enemy. It knows nothing about weapons,
## armor or status effects: callers hand it a final damage number.
## It also tracks "lasting injury": when a hit leaves the owner below
## [member injury_threshold] of max health, a small part of that damage
## lowers the healable cap until [method cure_injury] is called (special item
## or healer NPC).

signal health_changed(current: float, maximum: float)
signal damage_taken(amount: float)
signal healed(amount: float)
signal lasting_injury_changed(lasting_injury: float)
signal died

## Full health with no lasting injury.
@export var max_health: float = 100.0
## Training targets report the impact amount and keep their hit points.
@export var unlimited_health: bool = false
## Share of each qualifying hit's damage that becomes lasting injury.
@export_range(0.0, 1.0, 0.01) var injury_ratio: float = 0.05
## Hits only cause lasting injury once health is below this share of max.
@export_range(0.0, 1.0, 0.01) var injury_threshold: float = 0.5
## Lasting injury can never exceed this share of max health.
@export_range(0.0, 1.0, 0.01) var max_injury_ratio: float = 0.2

var current_health: float = 0.0
var lasting_injury: float = 0.0


func _ready() -> void:
	reset()


## Restores full health and clears lasting injury (zoo reset, respawn).
func reset() -> void:
	lasting_injury = 0.0
	current_health = max_health
	lasting_injury_changed.emit(lasting_injury)
	health_changed.emit(current_health, max_health)


func is_dead() -> bool:
	return current_health <= 0.0


## Highest health reachable by healing, given lasting injury.
func get_healable_max() -> float:
	return max_health - lasting_injury


func get_health_ratio() -> float:
	return current_health / max_health


## Applies final damage (armor already resolved). Returns the impact amount
## for unlimited-health targets, or the hit points lost otherwise.
func take_damage(amount: float) -> float:
	if amount <= 0.0 or is_dead():
		return 0.0
	if unlimited_health:
		damage_taken.emit(amount)
		return amount
	var taken := minf(amount, current_health)
	current_health -= taken
	if current_health > 0.0 and current_health < max_health * injury_threshold:
		_add_lasting_injury(taken * injury_ratio)
	damage_taken.emit(taken)
	health_changed.emit(current_health, max_health)
	if is_dead():
		died.emit()
	return taken


## Heals up to the healable max. Dead entities can't be healed. Returns the
## amount actually healed.
func heal(amount: float) -> float:
	if amount <= 0.0 or is_dead():
		return 0.0
	var healed_amount := clampf(get_healable_max() - current_health, 0.0, amount)
	if healed_amount <= 0.0:
		return 0.0
	current_health += healed_amount
	healed.emit(healed_amount)
	health_changed.emit(current_health, max_health)
	return healed_amount


## Removes all lasting injury (special item or healer NPC). Does not heal.
func cure_injury() -> void:
	if lasting_injury == 0.0:
		return
	lasting_injury = 0.0
	lasting_injury_changed.emit(lasting_injury)


func _add_lasting_injury(amount: float) -> void:
	var cap := max_health * max_injury_ratio
	var new_injury := minf(lasting_injury + amount, cap)
	if is_equal_approx(new_injury, lasting_injury):
		return
	lasting_injury = new_injury
	lasting_injury_changed.emit(lasting_injury)
