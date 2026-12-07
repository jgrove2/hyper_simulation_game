class_name LockOnComponent
extends Node
## Witcher-style target lock for the player.
##
## The lock-on button (middle click, Q or right stick click):
##   - not locked: locks onto the nearest living creature in range, preferring
##     the ones in front of the camera;
##   - locked, tapped: moves the lock to the next closest creature that hasn't
##     had it yet in this run of taps (so repeated taps go round everyone near,
##     nearest first, then start over);
##   - locked, held for [member release_hold_time]: lets go.
## The lock also lets go when the body dies or the target gets further than
## [member keep_range]. When the target dies, the lock jumps to the nearest
## creature still standing in range, or lets go if there is none.
##
## While locked, PlayerController aims the body (and so every swing) at the
## target and the CameraRig turns to keep it in view; LockOnMarker draws a dot
## on its centre.

signal target_changed(target: Creature)

## The player's body. Defaults to the parent.
@export var body: Creature
## Furthest a creature can be to be locked onto, in metres.
@export var lock_range: float = 12.0
## The lock lets go once the target is further than this.
@export var keep_range: float = 18.0
## Half-angle in degrees of the cone in front of the camera that the first
## lock prefers. Nothing in it: the nearest creature anywhere in range.
@export_range(0.0, 180.0) var view_cone_degrees: float = 60.0
## Seconds the button is held to let go of the lock.
@export var release_hold_time: float = 0.4
## Reads the lock_on action itself. Off in tests that drive it by hand.
@export var handle_input: bool = true

## The locked creature, or null.
var target: Creature = null

## Creatures that already had the lock in this run of taps.
var _visited: Array[Creature] = []
var _hold_time: float = 0.0
var _was_down: bool = false
## The current press already did its job (a fresh lock or a release); its
## let-go must not also cycle.
var _press_used: bool = false


## Where the lock dot sits on [param creature]: the middle of its body
## capsule.
static func center_of(creature: Creature) -> Vector3:
	if creature.collision != null and creature.collision.is_inside_tree():
		return creature.collision.global_position
	return creature.global_position + Vector3.UP * 0.5


func _ready() -> void:
	if body == null and get_parent() is Creature:
		body = get_parent()


func _physics_process(delta: float) -> void:
	if handle_input:
		update_button(Input.is_action_pressed(&"lock_on"), delta)
	validate()


func is_locked() -> bool:
	return target != null


## Feeds the button's state for this step: press locks (or, already locked,
## arms a cycle that fires on let-go), hold releases.
func update_button(down: bool, delta: float) -> void:
	if down and not _was_down:
		_hold_time = 0.0
		_press_used = false
		if target == null:
			lock_nearest()
			_press_used = true
	elif down:
		_hold_time += delta
		if not _press_used and _hold_time >= release_hold_time:
			release()
			_press_used = true
	elif _was_down and not _press_used:
		cycle()
	_was_down = down


## Locks onto the best creature to start with. Returns it (null = none near).
func lock_nearest() -> Creature:
	_visited.clear()
	var candidates := get_candidates()
	var in_view := candidates.filter(_in_view)
	var pick: Creature = null
	if not in_view.is_empty():
		pick = in_view[0]
	elif not candidates.is_empty():
		pick = candidates[0]
	_set_target(pick)
	return pick


## Moves the lock to the closest creature that hasn't had it in this run of
## taps; once everyone near has, starts the run over. Not locked: locks.
func cycle() -> Creature:
	if target == null:
		return lock_nearest()
	var candidates := get_candidates()
	candidates.erase(target)
	if candidates.is_empty():
		return target
	var fresh := candidates.filter(func(c: Creature) -> bool: return not _visited.has(c))
	if fresh.is_empty():
		_visited.clear()
		fresh = candidates
	_set_target(fresh[0])
	return target


## Lets go of the lock.
func release() -> void:
	_visited.clear()
	_set_target(null)


## Drops a lock that no longer holds: a dead or vanished target hands it to
## the nearest creature left, one out of range lets go. Runs every step.
func validate() -> void:
	if target == null:
		return
	if body == null or not is_instance_valid(body) or body.health.is_dead():
		release()
		return
	if not is_instance_valid(target) or not target.is_inside_tree() or target.health.is_dead():
		var next := get_candidates()
		_set_target(next[0] if not next.is_empty() else null)
		return
	if _flat_distance(target) > keep_range:
		release()


## Living creatures in [member lock_range] other than the body, nearest first.
func get_candidates() -> Array[Creature]:
	var found: Array[Creature] = []
	if body == null or not body.is_inside_tree():
		return found
	for node in body.get_tree().get_nodes_in_group(&"creature"):
		var creature := node as Creature
		if creature == null or creature == body or not creature.is_inside_tree():
			continue
		if not creature.is_node_ready() or creature.health.is_dead():
			continue
		if _flat_distance(creature) <= lock_range:
			found.append(creature)
	found.sort_custom(func(a: Creature, b: Creature) -> bool: return _flat_distance(a) < _flat_distance(b))
	return found


func _set_target(creature: Creature) -> void:
	if creature != null and not _visited.has(creature):
		_visited.append(creature)
	if creature == target:
		return
	target = creature
	target_changed.emit(target)


func _flat_distance(creature: Creature) -> float:
	var d := creature.global_position - body.global_position
	return Vector2(d.x, d.z).length()


## Whether [param creature] is inside the cone in front of the camera (or the
## body's aim, without a camera).
func _in_view(creature: Creature) -> bool:
	var forward := body.facing.aim_vector
	var camera := body.get_viewport().get_camera_3d()
	if camera != null:
		forward = -camera.global_basis.z
	forward.y = 0.0
	var to := creature.global_position - body.global_position
	to.y = 0.0
	if forward.length_squared() < 0.0001 or to.length_squared() < 0.0001:
		return true
	return rad_to_deg(forward.angle_to(to)) <= view_cone_degrees
