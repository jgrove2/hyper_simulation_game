class_name SkittishAnimalController
extends EntityController
## A ground animal that grazes near its spawn and bolts from the player.

enum State { GRAZING, WANDERING, FLEEING, ALERT }

@export var body: Creature
@export var agent: NavigationAgent3D
@export var wander_radius: float = 4.0
@export_range(0.0, 1.0) var walk_fraction: float = 0.28
@export var startle_distance: float = 4.5
@export var safe_distance: float = 8.0
@export var alert_time: float = 2.0

var state: State = State.GRAZING
var _home: Vector3
var _move := Vector2.ZERO
var _look: Variant = null
var _state_left: float
var _repath_left: float = 0.0


func _ready() -> void:
	_home = body.global_position
	_start_grazing()


func _physics_process(delta: float) -> void:
	_move = Vector2.ZERO
	_look = null
	if body.health.is_dead() or body.is_stunned():
		return

	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var distance := INF
	if is_instance_valid(player):
		distance = _flat(body.global_position - player.global_position).length()

	if distance < startle_distance and state != State.FLEEING:
		state = State.FLEEING
		_repath_left = 0.0

	match state:
		State.GRAZING:
			_state_left -= delta
			if _state_left <= 0.0:
				_start_wandering()
		State.WANDERING:
			if not _follow_path(walk_fraction):
				_start_grazing()
		State.FLEEING:
			if distance >= maxf(safe_distance, startle_distance):
				state = State.ALERT
				_state_left = alert_time
			else:
				_flee_from(player.global_position, delta)
		State.ALERT:
			if is_instance_valid(player):
				_look = _flat(player.global_position - body.global_position)
			_state_left -= delta
			if _state_left <= 0.0:
				_start_grazing()


func get_view_yaw() -> float:
	return 0.0


func _read_move_input() -> Vector2:
	return _move


func _read_aim() -> Variant:
	return _look


func _start_grazing() -> void:
	state = State.GRAZING
	_state_left = randf_range(3.0, 5.0)


func _start_wandering() -> void:
	var map := agent.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) > 0:
		for attempt in 4:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
			var point := _home + offset * randf_range(wander_radius * 0.5, wander_radius)
			var target := NavigationServer3D.map_get_closest_point(map, point)
			if _path_length(map, target) < INF:
				agent.target_position = target
				state = State.WANDERING
				return
	_start_grazing()


func _flee_from(threat: Vector3, delta: float) -> void:
	var map := agent.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return
	_repath_left -= delta
	if _repath_left <= 0.0:
		_repath_left = 0.35
		var away := _flat(body.global_position - threat).normalized()
		if away.is_zero_approx():
			away = Vector3.FORWARD
		var best_target := body.global_position
		var current_distance := _flat(best_target - threat).length()
		var best_score := -INF
		for angle: float in [0.0, PI / 4.0, -PI / 4.0, PI / 2.0, -PI / 2.0]:
			var point := body.global_position + away.rotated(Vector3.UP, angle) * safe_distance
			var target := NavigationServer3D.map_get_closest_point(map, point)
			var distance := _flat(target - threat).length()
			if distance <= current_distance:
				continue
			var score := distance - _path_length(map, target) * 0.45
			if score > best_score:
				best_target = target
				best_score = score
		agent.target_position = best_target
		if best_score == -INF:
			_repath_left = 0.1
	_follow_path(1.0)


func _path_length(map: RID, target: Vector3) -> float:
	if _flat(target - body.global_position).length_squared() < 1.0:
		return INF
	var path := NavigationServer3D.map_get_path(
		map, body.global_position, target, true, agent.navigation_layers
	)
	if path.size() < 2 or path[-1].distance_squared_to(target) >= 0.25:
		return INF
	# Baked navigation can include low rock edges that the body cannot step onto.
	for waypoint in path:
		var offset := _flat(waypoint - body.global_position)
		if offset.length_squared() >= 0.25:
			if body.test_move(body.global_transform, offset.limit_length(0.6)):
				return INF
			break
	var length := body.global_position.distance_to(path[0])
	for i in range(1, path.size()):
		length += path[i - 1].distance_to(path[i])
	return length


func _follow_path(strength: float) -> bool:
	var next := agent.get_next_path_position()
	if agent.is_navigation_finished():
		return false
	var direction := _flat(next - body.global_position).normalized()
	_move = Vector2(direction.x, direction.z) * strength
	return true


static func _flat(direction: Vector3) -> Vector3:
	return Vector3(direction.x, 0.0, direction.z)
