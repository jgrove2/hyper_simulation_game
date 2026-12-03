class_name PickupComponent
extends Node
## Lets a creature pick up ItemPickups. Each physics step it lists the
## pickups within [member reach] of [member body] and keeps one of them
## [member focused]: the one interact takes.
##
## Interact takes the focused item when it is let go. The UI outlines that
## item at all times, but names nothing until the show pickups button
## (Ctrl) is held: that is reveal mode ([member revealing]), where the UI names
## the loot and the player chooses. Letting go of it takes nothing.
## [method cancel] (Esc) forgets an interact press and ends reveal mode until
## the show pickups button is pressed again.
##
## Choosing: every item in reach gets a score, its ground distance plus
## [member facing_weight] metres per radian away from where the body faces;
## the lowest wins. Focus is sticky: it moves only when another item's score
## is [member stickiness] better. [method set_hovered] (the mouse over an item
## or its tag) overrides the score for as long as it lasts. In reveal mode
## [method cycle_focus] (Tab) steps through the items and holds the choice
## until the body walks or turns away.
##
## Items flagged [member ItemData.auto_pickup] are taken on touch when the
## creature already carries some. A bag that won't take an item leaves it on
## the ground and [signal refused] says so.
##
## It holds no UI: PickupPrompt, LootLabels and PickupFeed listen to it.

signal focus_changed(pickup: ItemPickup)
## The pickups in reach changed.
signal nearby_changed(pickups: Array[ItemPickup])
## Reveal mode started or ended.
signal revealing_changed(on: bool)
signal picked_up(item: ItemData, count: int)
## The inventory had no room for [param pickup].
signal refused(pickup: ItemPickup)

@export var body: Node3D
@export var controller: EntityController
@export var inventory: InventoryComponent
## Dead creatures can't pick things up. Optional.
@export var health: HealthComponent
## Where the body looks. Optional: without it only distance counts.
@export var facing: FacingComponent
## Ground distance (metres) at which a pickup can be taken.
@export var reach: float = 1.8
## Ground distance at which an auto-pickup item is taken.
@export var touch_radius: float = 0.6
## Metres added to an item's score per radian away from the facing.
@export var facing_weight: float = 0.4
## How much better another item must score to take the focus (share).
@export_range(0.0, 0.9, 0.01) var stickiness: float = 0.2
## A cycled choice is dropped after walking this far (metres)...
@export var pin_distance: float = 0.5
## ...or turning this far (degrees).
@export var pin_angle_degrees: float = 60.0
## Input action that picks up (shown in the prompt).
@export var action: StringName = &"interact"

## The item interact takes, or null.
var focused: ItemPickup
## Every pickup in reach. Items keep their place while they stay in reach, so
## cycling goes round in a steady order; new ones are added best score first.
var nearby: Array[ItemPickup] = []
## Item under the mouse (set by the UI), in reach or not.
var hovered: ItemPickup

## The show pickups button is being held: show the loot.
var revealing: bool = false
## Something else has interact now (the LootComponent, when a corpse beats
## every item in reach): nothing is focused, so nothing is outlined or taken.
## Auto-pickup on touch still works.
var suppressed: bool = false

## Interact was pressed and not let go yet.
var _pressed: bool = false
## Cancelled while the show pickups button was down: wait for a new press.
var _reveal_blocked: bool = false
## Cycled choice, with where the body stood and looked when it was made.
var _pinned: ItemPickup
var _pin_position: Vector3
var _pin_facing: Vector3


func _ready() -> void:
	if body == null and get_parent() is Node3D:
		body = get_parent()


## A release that happens while the game is paused or the window is away is
## not a choice: forget the press.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel()


func _physics_process(_delta: float) -> void:
	update()


## One step: refresh what is in reach and act on the buttons.
func update() -> void:
	refresh()
	if not _can_act():
		cancel()
		return
	_auto_pickup()
	if controller == null:
		return
	_update_revealing()
	if controller.is_interact_pressed():
		_pressed = true
	if _pressed and not controller.is_interact_held():
		_release()
	elif revealing and controller.is_cycle_pickup_pressed():
		cycle_focus()


## Forgets the interact press and leaves reveal mode without taking anything.
func cancel() -> void:
	_pressed = false
	_pinned = null
	_reveal_blocked = true
	_set_revealing(false)


## Re-reads the pickups in reach without acting on input.
func refresh() -> void:
	var none: Array[ItemPickup] = []
	_set_nearby(find_in_reach() if _can_act() else none)


## Takes the focused item. Returns true if something was taken.
func interact() -> bool:
	return pick_up(focused)


## Moves the focus to the next ([param step] 1) or previous (-1) item in
## reach. It stays there until the body walks or turns away.
func cycle_focus(step: int = 1) -> void:
	if nearby.is_empty():
		return
	var index := nearby.find(focused)
	_pinned = nearby[posmod(index + step, nearby.size())]
	_pin_position = body.global_position
	_pin_facing = _facing_vector()
	_set_focused(_pinned)


## The UI says which item the mouse is over (null = none). An item in reach
## takes the focus while it is hovered.
func set_hovered(pickup: ItemPickup) -> void:
	if pickup == hovered:
		return
	hovered = pickup
	# Pointing at something new beats an earlier Tab choice.
	if pickup != null and nearby.has(pickup):
		_pinned = null
		_set_focused(pickup)


## Position of the focused item in [member nearby], from 1 (0 = none).
func get_focus_number() -> int:
	return nearby.find(focused) + 1


## Lower is better: ground distance plus the penalty for facing away.
func score(pickup: ItemPickup) -> float:
	var offset := pickup.global_position - body.global_position
	offset.y = 0.0
	var dist := offset.length()
	var look := _facing_vector()
	if look == Vector3.ZERO or dist < 0.05:
		return dist
	return dist + facing_weight * look.angle_to(offset)


## Pickups within reach, best score first.
func find_in_reach() -> Array[ItemPickup]:
	var found: Array[ItemPickup] = []
	if body == null or not body.is_inside_tree():
		return found
	var scores := {}
	for node in body.get_tree().get_nodes_in_group(&"item_pickup"):
		var pickup := node as ItemPickup
		if pickup == null or pickup.item == null or pickup.is_queued_for_deletion():
			continue
		if _ground_distance(pickup) <= reach:
			found.append(pickup)
			scores[pickup] = score(pickup)
		else:
			pickup.auto_pickup_blocked = false
	found.sort_custom(func(a: ItemPickup, b: ItemPickup) -> bool: return scores[a] < scores[b])
	return found


func pick_up(pickup: ItemPickup) -> bool:
	if pickup == null or not _can_act():
		return false
	var item := pickup.item
	if not pickup.give_to(inventory):
		# Don't try again on touch every step.
		pickup.auto_pickup_blocked = true
		refused.emit(pickup)
		return false
	if pickup.is_queued_for_deletion():
		_forget(pickup)
	picked_up.emit(item, 1)
	return true


## The interact key's label, e.g. "F".
func get_key_label() -> String:
	return key_label(action)


static func key_label(action_name: StringName) -> String:
	if InputMap.has_action(action_name):
		for event in InputMap.action_get_events(action_name):
			if event is InputEventKey:
				var key := event as InputEventKey
				var code := (
					key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
				)
				return OS.get_keycode_string(code)
	return String(action_name).capitalize()


## Interact was let go: take the focused item.
func _release() -> void:
	var choice := focused
	_pressed = false
	_pinned = null
	pick_up(choice)


## Reveal mode lasts as long as the show pickups button is down.
func _update_revealing() -> void:
	var held := controller.is_show_pickups_held()
	if not held:
		_reveal_blocked = false
	_set_revealing(held and not _reveal_blocked)


func _set_revealing(on: bool) -> void:
	if on == revealing:
		return
	revealing = on
	revealing_changed.emit(on)


func _can_act() -> bool:
	return inventory != null and (health == null or not health.is_dead())


func _ground_distance(pickup: ItemPickup) -> float:
	var offset := pickup.global_position - body.global_position
	return Vector2(offset.x, offset.z).length()


func _facing_vector() -> Vector3:
	return facing.aim_vector if facing != null else Vector3.ZERO


## Takes touched auto-pickup items the creature already carries some of.
func _auto_pickup() -> void:
	for pickup in nearby.duplicate():
		if (
			is_instance_valid(pickup)
			and pickup.item.auto_pickup
			and not pickup.auto_pickup_blocked
			and _ground_distance(pickup) <= touch_radius
			and inventory.has_item(pickup.item)
		):
			pick_up(pickup)


func _set_nearby(found: Array[ItemPickup]) -> void:
	var list: Array[ItemPickup] = []
	for pickup in nearby:
		if is_instance_valid(pickup) and found.has(pickup):
			list.append(pickup)
	for pickup in found:
		if not list.has(pickup):
			list.append(pickup)
	if list != nearby:
		nearby = list
		nearby_changed.emit(nearby)
	_set_focused(null if suppressed and not revealing else _choose_focus(found))


## [param found] is sorted best score first.
func _choose_focus(found: Array[ItemPickup]) -> ItemPickup:
	if found.is_empty():
		_pinned = null
		return null
	if is_instance_valid(_pinned) and found.has(_pinned) and not _left_pin():
		return _pinned
	_pinned = null
	if is_instance_valid(hovered) and found.has(hovered):
		return hovered
	if (
		is_instance_valid(focused)
		and found.has(focused)
		and score(found[0]) >= score(focused) * (1.0 - stickiness)
	):
		return focused
	return found[0]


func _left_pin() -> bool:
	var walked := body.global_position - _pin_position
	if Vector2(walked.x, walked.z).length() > pin_distance:
		return true
	var look := _facing_vector()
	return look != Vector3.ZERO and rad_to_deg(look.angle_to(_pin_facing)) > pin_angle_degrees


## Drops a taken pickup from the lists at once (it frees at frame end).
func _forget(pickup: ItemPickup) -> void:
	if pickup == hovered:
		hovered = null
	if pickup == _pinned:
		_pinned = null
	var index := nearby.find(pickup)
	if index < 0:
		return
	nearby.remove_at(index)
	nearby_changed.emit(nearby)
	var left: Array[ItemPickup] = find_in_reach()
	left.assign(left.filter(func(p: ItemPickup) -> bool: return nearby.has(p)))
	_set_focused(_choose_focus(left))


func _set_focused(pickup: ItemPickup) -> void:
	if not is_instance_valid(focused):
		focused = null
	if pickup == focused:
		return
	focused = pickup
	focus_changed.emit(focused)
