class_name NpcController
extends EntityController
## Brain of a hostile humanoid NPC. Each physics step [method tick] looks at
## the target (the living member of [member target_group] nearest to the
## body), picks a state and sets the "buttons" the body reads: move, aim,
## attack and draw/holster.
##
## IDLE: stands at home. ALERT: noticed the target, draws its weapon.
## CHASE: walks to it. ATTACK: in reach, taps light attacks with a pause
## between swings. RETURN: lost it, holsters and walks home.
## Defence: it hears the target's light swings coming
## (MeleeAttackComponent.strike_in) and, if the target is in reach and in
## front, may tap the block button to parry (parry_chance), aiming the press
## at the middle of its perfect window with a little jitter, but never faster
## than its reaction_time. Heavies give no warning, so it never parries them.
## With a shield it holds the block between its own swings (block_chance)
## while the target is in reach, lets go to swing and drops the guard under
## guard_min_stamina. While stunned it lets go of every button and keeps its
## state. After a perfect parry it swings again after punish_pause.
## The target is noticed by distance alone: no vision cone, line of sight or
## hearing yet. Walking follows [member agent]'s path, or a straight line on
## maps without navigation. Moves are in world space (view yaw 0).
## Root motion: while an attack or flinch moves the body by its animation
## (RootMotionComponent), the brain lets go of the move input and tells the
## agent the body's real velocity (so others avoid it), and the path is
## asked for again from wherever the step left it the moment it ends, so
## walking picks up from there instead of snapping back to the old path.

signal state_changed(previous: State, current: State)

enum State { IDLE, ALERT, CHASE, ATTACK, RETURN }

@export_group("Components")
@export var body: CharacterBody3D
@export var agent: NavigationAgent3D
@export var health: HealthComponent
@export var stamina: StaminaComponent
@export var movement: MovementComponent
@export var facing: FacingComponent
@export var weapon: WeaponComponent
@export var weapon_visual: WeaponVisualComponent
@export var attack: MeleeAttackComponent
@export var parry: ParryComponent
@export var off_hand: OffHandComponent
@export var stun: StunComponent
## Optional: animation moves the body during attacks and flinches.
@export var root_motion: RootMotionComponent

@export_group("Target")
## Only members of this group are attacked.
@export var target_group: StringName = &"player"
## Notices the target at this distance or closer (metres, any direction).
@export var notice_distance: float = 8.0
## Gives up when the target is further away than this (metres).
@export var give_up_distance: float = 15.0
## How close to home counts as being back (metres).
@export var home_tolerance: float = 0.4

@export_group("Combat")
## Share of the weapon's hit_radius it closes to before attacking. It only
## chases again once the target is out of the full hit_radius.
@export_range(0.1, 1.0, 0.05) var approach_ratio: float = 0.85
## Share of the weapon's hit_arc_degrees the target must be in to swing
## (facing locks during the swing, so the aim has to be good first).
@export_range(0.05, 1.0, 0.05) var aim_arc_ratio: float = 0.25
## Seconds the attack button is held per swing. Kept to at most half of the
## attack's hold_threshold, so it is always a light attack.
@export var tap_time: float = 0.05
## Seconds between the end of a swing and the next one.
@export var attack_pause: float = 0.5

@export_group("Defence")
## Chance (0..1) to try to parry a light swing it sees coming.
@export_range(0.0, 1.0) var parry_chance: float = 0.0
## Seconds it needs to react: swings striking sooner are not parried, and
## the press never comes sooner than this.
@export var reaction_time: float = 0.18
## Most seconds the parry press lands early or late.
@export var parry_jitter: float = 0.08
## Seconds the block button is held for a parry press.
@export var parry_tap_time: float = 0.05
## With a shield: chance (0..1) to raise it between its own swings.
@export_range(0.0, 1.0) var block_chance: float = 0.8
## With a shield: the guard drops below this share of max stamina.
@export_range(0.0, 1.0) var guard_min_stamina: float = 0.25
## Seconds before the next swing after a perfect parry (instead of attack_pause).
@export var punish_pause: float = 0.1

@export_group("Navigation")
## Seconds between path updates while walking.
@export var repath_interval: float = 0.2

var state: State = State.IDLE
## Who it is after; null when there is nobody alive to fight.
var target: Node3D
## Where it returns to: where the body was at the first tick.
var home_position: Vector3
## Rolls for parries and shield guards. Seed it for repeatable fights.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _has_home: bool = false
var _move: Vector3 = Vector3.ZERO
var _aim: Variant = null
var _attack_held: bool = false
var _toggle_pressed: bool = false
var _tap_left: float = 0.0
var _pause_left: float = 0.0
var _repath_left: float = 0.0
## It took the weapon out itself, so it puts it away when the fight is over.
var _drew_weapon: bool = false
## Direction the avoidance asks for; valid once the agent has answered.
var _safe_move: Vector3 = Vector3.ZERO
var _has_safe_move: bool = false
var _uses_avoidance: bool = false
var _block_held: bool = false
## Seconds until the planned parry press (-1 = none planned).
var _parry_press_in: float = -1.0
## Seconds the parry press keeps the block button down.
var _parry_tap_left: float = 0.0
## Shield guard: decided for this stretch between swings, and whether it is up.
var _guard_decided: bool = false
var _guard_up: bool = false
## The target's attack component it listens to.
var _watched: MeleeAttackComponent
## Root motion moved the body on the last tick.
var _root_driven: bool = false


## Ground direction between two points, unit length (zero when they meet).
static func flat_direction(from: Vector3, to: Vector3) -> Vector3:
	return Vector3(to.x - from.x, 0.0, to.z - from.z).normalized()


## Ground distance between two points.
static func flat_distance(from: Vector3, to: Vector3) -> float:
	return Vector2(to.x - from.x, to.z - from.z).length()


func _ready() -> void:
	if body == null:
		body = get_parent() as CharacterBody3D
	if agent != null:
		_uses_avoidance = agent.avoidance_enabled
		agent.velocity_computed.connect(_on_velocity_computed)
	if parry != null:
		parry.parried.connect(_on_parried)
	rng.randomize()


func _physics_process(delta: float) -> void:
	tick(delta)


## World-space moves: x = +X (east), y = +Z (south).
func get_view_yaw() -> float:
	return 0.0


## Thinks one step. Called from _physics_process; tests call it directly.
func tick(delta: float) -> void:
	if not _has_home:
		_has_home = true
		home_position = body.global_position
	_move = Vector3.ZERO
	_aim = null
	_toggle_pressed = false
	if health.is_dead():
		_stop()
		return
	if is_stunned():
		_release_buttons()
		return
	var root_driven := is_root_motion_driving()
	if _root_driven and not root_driven:
		# The step put the body somewhere new: path from here, now.
		_repath_left = 0.0
		_has_safe_move = false
	_root_driven = root_driven
	if agent != null and agent.avoidance_enabled != _uses_avoidance:
		agent.avoidance_enabled = _uses_avoidance
	target = _find_target()
	_watch(target)
	var distance := INF
	if target != null:
		distance = flat_distance(body.global_position, target.global_position)
	var reach := _get_reach()
	var ready := weapon_visual.is_ready_to_attack()
	var busy := attack.is_busy()
	var at_home := flat_distance(body.global_position, home_position) <= home_tolerance
	_set_state(next_state(state, distance, reach, ready, busy, at_home))
	_repath_left -= delta
	_update_tap(delta, busy)
	_update_parry_press(delta)
	var guard_wanted := false
	if target != null and state in [State.ALERT, State.CHASE, State.ATTACK]:
		_aim = flat_direction(body.global_position, target.global_position)
	match state:
		State.ALERT:
			_draw_weapon()
		State.CHASE:
			_walk_to(target.global_position)
		State.ATTACK:
			guard_wanted = _update_attack(distance, reach, busy)
		State.RETURN:
			_holster_weapon()
			_walk_to(home_position)
		State.IDLE:
			_holster_weapon()
	_update_guard(guard_wanted)
	_block_held = _guard_up or _parry_tap_left > 0.0
	if root_driven:
		# The animation has the body: no walking against it.
		_move = Vector3.ZERO
	if _move == Vector3.ZERO and _uses_avoidance:
		# Moved by root motion, others still see where it is going.
		var real := Vector3(body.velocity.x, 0.0, body.velocity.z) if root_driven else Vector3.ZERO
		agent.velocity = real
		_has_safe_move = false


## The state that follows [param current]. [param distance] is to the target
## (INF without one), [param reach] the weapon's hit radius, [param ready]
## whether the weapon is drawn, [param busy] whether a swing is under way.
func next_state(
	current: State, distance: float, reach: float, ready: bool, busy: bool, at_home: bool
) -> State:
	match current:
		State.IDLE:
			return State.ALERT if distance <= notice_distance else State.IDLE
		State.RETURN:
			if distance <= notice_distance:
				return State.ALERT
			return State.IDLE if at_home else State.RETURN
	if current == State.ATTACK and busy:
		return State.ATTACK
	if distance > give_up_distance:
		return State.RETURN
	if not ready:
		return State.ALERT
	var range_now := reach if current == State.ATTACK else reach * approach_ratio
	return State.ATTACK if distance <= range_now else State.CHASE


## Whether a swing may start now.
func can_swing(
	distance: float, reach: float, aimed: bool, is_exhausted: bool, busy: bool, pause_left: float
) -> bool:
	return distance <= reach and aimed and not is_exhausted and not busy and pause_left <= 0.0


## Seconds the attack button stays down, safely a light attack.
func get_tap_time() -> float:
	return minf(tap_time, attack.hold_threshold * 0.5)


func is_stunned() -> bool:
	return stun != null and stun.is_stunned()


## Whether an animation's root motion is moving the body now.
func is_root_motion_driving() -> bool:
	return root_motion != null and root_motion.is_driving()


## A parry press is planned or under way.
func is_parry_planned() -> bool:
	return _parry_press_in >= 0.0 or _parry_tap_left > 0.0


## Seconds from now to press block for a strike [param seconds] away, or -1
## when it should not try: the swing comes faster than [member reaction_time].
## [param jitter] is the random offset (within +-parry_jitter).
func get_parry_press_delay(seconds: float, perfect_window: float, jitter: float) -> float:
	if seconds < reaction_time:
		return -1.0
	return maxf(seconds - perfect_window / 2.0 + jitter, reaction_time)


## Hears a swing of the target's coming in [param seconds] and maybe plans
## a parry press.
func on_target_strike_in(seconds: float) -> void:
	if parry_chance <= 0.0 or target == null or health.is_dead() or is_stunned():
		return
	if parry == null or weapon == null or weapon.get_active_weapon() == null:
		return
	# A raised shield already covers it.
	if _guard_up:
		return
	var data := weapon.get_active_weapon()
	var source_reach := _get_reach()
	if target is VoidCreature:
		var their := (target as VoidCreature).weapon.get_active_weapon()
		if their != null:
			source_reach = their.hit_radius
	if flat_distance(body.global_position, target.global_position) > source_reach:
		return
	if not HitboxComponent.is_in_arc(
		body.global_position, facing.aim_vector, target.global_position, data.parry_arc_degrees
	):
		return
	if rng.randf() >= parry_chance:
		return
	var delay := get_parry_press_delay(
		seconds, data.perfect_parry_window, rng.randf_range(-parry_jitter, parry_jitter)
	)
	if delay >= 0.0:
		_parry_press_in = delay


func _read_move_input() -> Vector2:
	var move := _move
	if _move != Vector3.ZERO and _has_safe_move and agent.avoidance_enabled:
		move = _safe_move
	return Vector2(move.x, move.z)


func _read_aim() -> Variant:
	return _aim


func _read_attack_held() -> bool:
	return _attack_held


func _read_toggle_weapon_pressed() -> bool:
	return _toggle_pressed


func _read_block_held() -> bool:
	return _block_held


func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	var previous := state
	state = new_state
	_repath_left = 0.0
	_has_safe_move = false
	state_changed.emit(previous, state)


func _stop() -> void:
	_release_buttons()
	_watch(null)
	target = null
	_drew_weapon = false
	_set_state(State.IDLE)
	# A corpse is no obstacle.
	if agent != null:
		agent.avoidance_enabled = false


## Nearest living member of the target group, or null.
func _find_target() -> Node3D:
	var nearest: Node3D = null
	for node in get_tree().get_nodes_in_group(target_group):
		var candidate := node as Node3D
		if candidate == null or candidate == body:
			continue
		if candidate is Creature and (candidate as Creature).health.is_dead():
			continue
		if (
			nearest == null
			or (
				flat_distance(body.global_position, candidate.global_position)
				< flat_distance(body.global_position, nearest.global_position)
			)
		):
			nearest = candidate
	return nearest


func _get_reach() -> float:
	var data := weapon.get_active_weapon()
	return data.hit_radius if data != null else 0.0


func _get_arc() -> float:
	var data := weapon.get_active_weapon()
	return data.hit_arc_degrees if data != null else 0.0


## Lets go of every button and forgets planned presses (keeps the state).
func _release_buttons() -> void:
	_attack_held = false
	_block_held = false
	_parry_press_in = -1.0
	_parry_tap_left = 0.0
	_guard_up = false
	_guard_decided = false


## Listens to [param new_target]'s swings (VoidCreatures only).
func _watch(new_target: Node3D) -> void:
	var watched: MeleeAttackComponent = null
	if new_target is VoidCreature:
		watched = (new_target as VoidCreature).attack
	if watched == _watched:
		return
	if (
		_watched != null
		and is_instance_valid(_watched)
		and _watched.strike_in.is_connected(on_target_strike_in)
	):
		_watched.strike_in.disconnect(on_target_strike_in)
	_watched = watched
	if _watched != null:
		_watched.strike_in.connect(on_target_strike_in)


## Taps a light attack when the target is in reach and aimed at and the
## pause after the last swing is over. Returns whether a shield should go up
## instead (between swings, with the target in reach).
func _update_attack(distance: float, reach: float, busy: bool) -> bool:
	var aimed := (
		target != null
		and HitboxComponent.is_in_arc(
			body.global_position,
			facing.aim_vector,
			target.global_position,
			_get_arc() * aim_arc_ratio
		)
	)
	var swing_ready := can_swing(
		distance,
		reach,
		aimed,
		stamina.is_exhausted(),
		busy or _attack_held or is_parry_planned(),
		_pause_left
	)
	if swing_ready and (parry == null or not parry.is_busy()):
		_attack_held = true
		_tap_left = get_tap_time()
		_pause_left = attack_pause
		return false
	return not swing_ready and distance <= reach and not busy and not _attack_held


## Lets go of the attack button in time; the pause runs between swings.
func _update_tap(delta: float, busy: bool) -> void:
	if _attack_held:
		_tap_left -= delta
		if _tap_left <= 0.0:
			_attack_held = false
	elif not busy:
		_pause_left = maxf(_pause_left - delta, 0.0)


## Counts down to the planned parry press, then holds block for a tap.
func _update_parry_press(delta: float) -> void:
	if _parry_tap_left > 0.0:
		_parry_tap_left = maxf(_parry_tap_left - delta, 0.0)
	if _parry_press_in >= 0.0:
		_parry_press_in -= delta
		if _parry_press_in <= 0.0:
			_parry_press_in = -1.0
			_parry_tap_left = parry_tap_time


## Shield guard: raised between its own swings when [param wanted], decided
## once per stretch by block_chance; dropped when tired.
func _update_guard(wanted: bool) -> void:
	var has_shield := off_hand != null and off_hand.has_usable_shield()
	var rested := stamina.current_stamina >= stamina.max_stamina * guard_min_stamina
	if not (wanted and has_shield and rested and target != null):
		_guard_up = false
		_guard_decided = false
		return
	if not _guard_decided:
		_guard_decided = true
		_guard_up = rng.randf() < block_chance


func _draw_weapon() -> void:
	if (
		weapon_visual.get_shown_weapon() == null
		or weapon_visual.drawn
		or weapon_visual.is_drawing()
	):
		return
	_toggle_pressed = true
	_drew_weapon = true


func _holster_weapon() -> void:
	if not _drew_weapon or attack.is_busy() or not weapon_visual.is_ready_to_attack():
		return
	_toggle_pressed = weapon_visual.get_shown_weapon() != null
	_drew_weapon = false


func _walk_to(point: Vector3) -> void:
	_move = flat_direction(body.global_position, _next_point(point))
	if agent != null and agent.avoidance_enabled:
		agent.max_speed = movement.get_max_speed()
		agent.velocity = _move * agent.max_speed


## Next point to walk to on the way to [param point].
func _next_point(point: Vector3) -> Vector3:
	if agent == null or not _has_navigation():
		return point
	if _repath_left <= 0.0:
		_repath_left = repath_interval
		agent.target_position = point
	var next := agent.get_next_path_position()
	# The end of the path: cover the rest (off the mesh, close to a crate) directly.
	if agent.is_navigation_finished() or agent.get_current_navigation_path().is_empty():
		return point
	return next


## Whether the map has a navigation mesh and has synchronized it.
func _has_navigation() -> bool:
	var map := agent.get_navigation_map()
	return (
		NavigationServer3D.map_get_iteration_id(map) > 0
		and not NavigationServer3D.map_get_regions(map).is_empty()
	)


func _on_parried(_hit: HitData, perfect: bool) -> void:
	if perfect:
		_pause_left = punish_pause


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	var speed := movement.get_max_speed()
	_safe_move = safe_velocity / speed if speed > 0.0 else Vector3.ZERO
	_safe_move.y = 0.0
	_has_safe_move = true
