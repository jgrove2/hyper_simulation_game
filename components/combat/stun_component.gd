class_name StunComponent
extends Node
## Whether the body is stunned, and for how long. Shared by every Creature.
##
## A stun freezes the body's will: Creature ignores its controller's move
## and aim, and a VoidCreature drops its attack, block and parry. Stuns come
## from heavy and blunt hits (HurtboxComponent.stunned), from being perfect-
## parried (MeleeAttackComponent) and from a broken guard (OffHandComponent).
## A longer stun replaces a shorter one; a shorter one never cuts a longer
## one short. Death ends it.

signal stun_started(duration: float)
signal stun_ended

## Optional: death clears the stun.
@export var health: HealthComponent

## Seconds of stun left (0 = not stunned).
var time_left: float = 0.0


func _ready() -> void:
	if health != null:
		health.died.connect(clear)


func _physics_process(delta: float) -> void:
	tick(delta)


func is_stunned() -> bool:
	return time_left > 0.0


## Stuns for [param duration] seconds unless a longer stun is already running.
## Returns whether it took.
func stun(duration: float) -> bool:
	if duration <= 0.0 or duration <= time_left:
		return false
	if health != null and health.is_dead():
		return false
	time_left = duration
	stun_started.emit(duration)
	return true


## Counts the stun down by [param delta] seconds.
func tick(delta: float) -> void:
	if time_left <= 0.0:
		return
	time_left = maxf(time_left - delta, 0.0)
	if time_left <= 0.0:
		stun_ended.emit()


## Ends any stun now (death, revive).
func clear() -> void:
	if time_left <= 0.0:
		return
	time_left = 0.0
	stun_ended.emit()
