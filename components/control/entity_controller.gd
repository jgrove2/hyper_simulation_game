class_name EntityController
extends Node
## The brain slot of every Creature (voids, wolves). The body asks its
## controller every physics step where to go, where to aim and whether
## to attack; it never reads devices or AI itself.
##
## This base class stands still. PlayerController reads the player's
## devices. NpcController and WolfController handle combat AI, and
## SkittishAnimalController handles fleeing wildlife. Each button can be forced with its *_override
## variable (tests, cutscenes).

## When not null, returned instead of the real move input (tests, cutscenes).
var move_override: Variant = null
## Set to a Vector3 to force the aim (tests, cutscenes). Null = normal aim.
var aim_override: Variant = null
## Set to a bool to force the attack button (tests, scripts). Null = normal.
var attack_override: Variant = null
## Set to a bool to force the draw/holster press. Null = normal.
var toggle_weapon_override: Variant = null
## Set to a bool to force the block button. Null = normal.
var block_override: Variant = null
## Set to a bool to force the interact (pick up) press. Null = normal.
var interact_override: Variant = null
## Set to a bool to force the interact button being down. Null = normal.
var interact_held_override: Variant = null
## Set to a bool to force the "show pickups" button being down. Null = normal.
var show_pickups_override: Variant = null
## Set to a bool to force the "next item in reach" press. Null = normal.
var cycle_pickup_override: Variant = null


## Desired movement: x = right, y = down the screen, length 0..1.
func get_move_input() -> Vector2:
	if move_override != null:
		return move_override
	return _read_move_input()


## Camera yaw the move input is relative to. Defaults to the active camera.
func get_view_yaw() -> float:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	return camera.global_rotation.y if camera != null else 0.0


## Ground-plane direction the body should face, or null to face where it
## walks. The player aims with the mouse or right stick; an NPC aims at its
## target.
func get_aim() -> Variant:
	if aim_override != null:
		return aim_override
	return _read_aim()


## Whether the attack button is down. Tap = light, hold = heavy; the
## MeleeAttackComponent works out which.
func is_attack_held() -> bool:
	if attack_override != null:
		return attack_override
	return _read_attack_held()


## Whether the draw/holster button was pressed this step.
func is_toggle_weapon_pressed() -> bool:
	if toggle_weapon_override != null:
		return toggle_weapon_override
	return _read_toggle_weapon_pressed()


## Whether the block button is down.
func is_block_held() -> bool:
	if block_override != null:
		return block_override
	return _read_block_held()


## Whether the interact button (pick up) was pressed this step.
func is_interact_pressed() -> bool:
	if interact_override != null:
		return interact_override
	return _read_interact_pressed()


## Whether the interact button is down.
func is_interact_held() -> bool:
	if interact_held_override != null:
		return interact_held_override
	return _read_interact_held()


## Whether the "show pickups" button is down (shows the loot to choose from).
func is_show_pickups_held() -> bool:
	if show_pickups_override != null:
		return show_pickups_override
	return _read_show_pickups_held()


## Whether the "next item in reach" button was pressed this step.
func is_cycle_pickup_pressed() -> bool:
	if cycle_pickup_override != null:
		return cycle_pickup_override
	return _read_cycle_pickup_pressed()


# The devices or AI behind each button. Subclasses override these.
func _read_move_input() -> Vector2:
	return Vector2.ZERO


func _read_aim() -> Variant:
	return null


func _read_attack_held() -> bool:
	return false


func _read_toggle_weapon_pressed() -> bool:
	return false


func _read_block_held() -> bool:
	return false


func _read_interact_pressed() -> bool:
	return false


func _read_interact_held() -> bool:
	return false


func _read_show_pickups_held() -> bool:
	return false


func _read_cycle_pickup_pressed() -> bool:
	return false
