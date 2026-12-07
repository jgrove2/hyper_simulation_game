class_name WolfController
extends EntityController
## Simple territorial behavior for a wolf, driven through the Creature inputs.

enum State { IDLE, ALERT, CHASE, RETURN }

@export var body: Creature
@export var agent: NavigationAgent3D
@export var attack: MeleeAttackComponent
@export var notice_distance: float = 4.25
@export var leash_distance: float = 9.0
@export var bite_distance: float = 1.2
@export var alert_time: float = 0.35
@export var bite_pause: float = 0.6

var state: State = State.IDLE
var home_position: Vector3
var _move := Vector2.ZERO
var _aim: Variant = null
var _bite := false
var _alert_left := 0.0
var _bite_left := 0.0
var _repath_left := 0.0


func _ready() -> void:
	home_position = body.global_position
	attack.attack_finished.connect(_pause_after_bite)


func _physics_process(delta: float) -> void:
	_move = Vector2.ZERO
	_aim = null
	_bite = false
	if body.controller != self or body.health.is_dead() or body.is_stunned():
		return

	_bite_left = maxf(_bite_left - delta, 0.0)
	_repath_left -= delta
	if attack.is_busy():
		return

	var player := get_tree().get_first_node_in_group(&"player") as Creature
	if player != null and player.health.is_dead():
		player = null
	var within_territory := (
		player != null and _flat(player.global_position - home_position).length() <= leash_distance
	)
	var from_home := _flat(body.global_position - home_position).length()
	if state in [State.ALERT, State.CHASE] and (not within_territory or from_home > leash_distance):
		_change_state(State.RETURN)

	match state:
		State.IDLE:
			if (
				within_territory
				and _flat(player.global_position - body.global_position).length() <= notice_distance
				and _can_see(player)
			):
				_change_state(State.ALERT)
				_alert_left = alert_time
				_aim = _flat(player.global_position - body.global_position)
		State.ALERT:
			_aim = _flat(player.global_position - body.global_position)
			_alert_left -= delta
			if _alert_left <= 0.0:
				_change_state(State.CHASE)
		State.CHASE:
			var direction := _flat(player.global_position - body.global_position)
			if direction.length() <= bite_distance and _can_see(player):
				_aim = direction
				_bite = _bite_left <= 0.0
			else:
				_move_toward(player.global_position, 1.0)
		State.RETURN:
			if from_home <= 0.65:
				_change_state(State.IDLE)
			else:
				_move_toward(home_position, 0.45)


func get_view_yaw() -> float:
	return 0.0


func _read_move_input() -> Vector2:
	return _move


func _read_aim() -> Variant:
	return _aim


func _read_attack_held() -> bool:
	return _bite


func _pause_after_bite() -> void:
	_bite_left = bite_pause


func _change_state(next: State) -> void:
	state = next
	_repath_left = 0.0


func _move_toward(point: Vector3, strength: float) -> void:
	var next := point
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) > 0:
		if _repath_left <= 0.0:
			agent.target_position = point
			_repath_left = 0.25
		var waypoint := agent.get_next_path_position()
		if not agent.is_navigation_finished():
			next = waypoint
	var direction := _flat(next - body.global_position).normalized()
	_move = Vector2(direction.x, direction.z) * strength


func _can_see(target: Creature) -> bool:
	var from := body.global_position + Vector3.UP * 0.55
	var to := target.global_position + Vector3.UP * 0.65
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1, [body.get_rid(), target.get_rid()])
	return body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


static func _flat(direction: Vector3) -> Vector3:
	return Vector3(direction.x, 0.0, direction.z)
