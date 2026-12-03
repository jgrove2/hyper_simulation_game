class_name LootComponent
extends Node
## Lets a creature (the player) open lootable containers: corpses, later
## chests. Each physics step it picks the [member target], the best
## LootableComponent within [member reach], scored like item pickups: ground
## distance plus [member facing_weight] metres per radian away from where the
## body faces.
##
## Interact (F) is shared with picking up items. Whichever is better wins: the
## container when its score beats the best item in reach, else the item. While
## the container wins, the PickupComponent is told to stand aside
## ([member PickupComponent.suppressed]), so the item outline goes away and F
## opens the container instead. Holding Ctrl (choosing items) always leaves F
## to the items. Like picking up, it acts when interact is let go.
##
## It holds no UI: [signal loot_requested] is answered by the ContainerScreen,
## and the LootPrompt draws "[F] Loot Void Brute" over the target.

signal target_changed(target: LootableComponent)
## Interact was let go with a container targeted: open it.
signal loot_requested(target: LootableComponent)

@export var body: Node3D
@export var controller: EntityController
## Dead creatures loot nothing. Optional.
@export var health: HealthComponent
## Where the body looks. Optional: without it only distance counts.
@export var facing: FacingComponent
## Shares interact with this. Optional.
@export var pickups: PickupComponent
## Ground distance (metres) at which a container can be opened.
@export var reach: float = 1.8
## Metres added to a container's score per radian away from the facing.
@export var facing_weight: float = 0.4
## Input action that opens (shown in the prompt).
@export var action: StringName = &"interact"

var target: LootableComponent

var _pressed: bool = false
## Ignore interact until it is let go (the menu was just closed with it).
var _wait_release: bool = false


func _ready() -> void:
	if body == null and get_parent() is Node3D:
		body = get_parent()
	# Before the PickupComponent, so it knows this step whether to stand aside.
	process_physics_priority = -1


## Pausing (the loot menu opening) or losing the window forgets the press.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel()


func _physics_process(_delta: float) -> void:
	update()


## One step: choose the target and act on interact.
func update() -> void:
	_set_target(choose_target())
	if pickups != null:
		pickups.suppressed = target != null
	if controller == null or not _can_act():
		_pressed = false
		return
	var held := controller.is_interact_held()
	if _wait_release:
		if held:
			return
		_wait_release = false
	if controller.is_interact_pressed():
		_pressed = true
	if _pressed and not held:
		_pressed = false
		if target != null:
			open_target()


## Forgets an interact press; interact counts again once it is let go.
func cancel() -> void:
	_pressed = false
	_wait_release = true


## Asks for the target to be opened. Returns whether there was one.
func open_target() -> bool:
	if target == null or not target.is_lootable() or not _can_act():
		return false
	loot_requested.emit(target)
	return true


## The container interact opens now, or null (none in reach, an item is the
## better choice, or Ctrl is held to choose items).
func choose_target() -> LootableComponent:
	if not _can_act() or body == null or not body.is_inside_tree():
		return null
	if pickups != null and pickups.revealing:
		return null
	var best: LootableComponent = null
	var best_score := INF
	for node in body.get_tree().get_nodes_in_group(&"lootable"):
		var lootable := node as LootableComponent
		if lootable == null or not lootable.is_lootable() or lootable.body == body:
			continue
		if ground_distance(lootable.get_world_position()) > reach:
			continue
		var value := score(lootable.get_world_position())
		if value < best_score:
			best = lootable
			best_score = value
	if best == null or pickups == null:
		return best
	var items := pickups.find_in_reach()
	if not items.is_empty() and pickups.score(items[0]) < best_score:
		return null
	return best


## Lower is better: ground distance plus the penalty for facing away.
func score(point: Vector3) -> float:
	var offset := point - body.global_position
	offset.y = 0.0
	var dist := offset.length()
	var look := facing.aim_vector if facing != null else Vector3.ZERO
	if look == Vector3.ZERO or dist < 0.05:
		return dist
	return dist + facing_weight * look.angle_to(offset)


func ground_distance(point: Vector3) -> float:
	var offset := point - body.global_position
	return Vector2(offset.x, offset.z).length()


## The interact key's label, e.g. "F".
func get_key_label() -> String:
	return PickupComponent.key_label(action)


func _can_act() -> bool:
	return health == null or not health.is_dead()


func _set_target(lootable: LootableComponent) -> void:
	if not is_instance_valid(target):
		target = null
	if lootable == target:
		return
	target = lootable
	target_changed.emit(target)
