class_name Spawner
extends Marker3D
## Makes creatures at this marker: how many, when and where.
##
## Levels hold spawners instead of creatures, so a level is only terrain,
## props and spawners, and who appears is data. Who it makes comes from its
## templates:
## [br]- every Creature placed under it in the editor (a void NPC with its
## config, a wolf, ...). Those are placeholders: they show in the editor where
## things will appear, and when the game runs the spawner takes them out
## before they are ready and makes fresh copies of them, keeping whatever was
## changed on them in the inspector. A placeholder can carry a
## [code]spawn_weight[/code] metadata entry (a float, 1 when missing) for
## [constant RANDOM] picks.
## [br]- [member character_data], when set: one more template, built from the
## data.
## [br]How many: at most [member max_alive] at once and [member max_spawned]
## ever (0 = no limit). When it starts it makes the first [member max_alive]
## at once ([member stagger_initial] spaces them [member spawn_delay] apart).
## With [member respawn_on_death] each death of one of its creatures brings
## another [member spawn_delay] seconds later.
## [br]Where: within [member spread_radius] of the marker, at least
## [member min_separation] from the others it has alive, snapped to the
## navigation mesh when there is one. Spawned creatures become its children.

signal spawned(creature: Creature)

## How the next template is chosen.
enum Order {
	## Cycles through the templates.
	IN_ORDER,
	## Picks one at random, by [code]spawn_weight[/code].
	RANDOM,
}

## Metadata key on a placeholder for its weight in [constant RANDOM] picks.
const WEIGHT_META := &"spawn_weight"
## Tries to find a spot clear of the others before taking the last one.
const PLACEMENT_TRIES := 8

## A template made from data instead of a placeholder. Optional.
@export var character_data: CharacterData
## Which way spawned creatures face when they appear.
@export var facing: FacingComponent.Direction = FacingComponent.Direction.SOUTH
## Start when the level loads. Off = only when [method start] is called.
@export var spawn_on_ready: bool = true

@export_group("Count")
## Most of its creatures alive at once.
@export_range(1, 100, 1, "or_greater") var max_alive: int = 1
## Most creatures it ever makes. 0 = no limit.
@export_range(0, 1000, 1, "or_greater") var max_spawned: int = 0
## When one of its creatures dies, make another after [member spawn_delay].
@export var respawn_on_death: bool = false

@export_group("Timing")
## Seconds before a replacement appears; with [member stagger_initial] also
## the gap between the first ones.
@export_range(0.0, 600.0, 0.1, "or_greater", "suffix:s") var spawn_delay: float = 0.0
## Space the first [member max_alive] [member spawn_delay] apart instead of
## making them all at once.
@export var stagger_initial: bool = false

@export_group("Choice")
@export var order: Order = Order.IN_ORDER

@export_group("Placement")
## Spawns land anywhere within this distance of the marker. 0 = on it.
@export_range(0.0, 100.0, 0.1, "or_greater", "suffix:m") var spread_radius: float = 0.0
## Keep spawns at least this far from the others alive, when there is room.
@export_range(0.0, 10.0, 0.1, "or_greater", "suffix:m") var min_separation: float = 1.0
## Put spread spawns on the closest walkable point of the navigation mesh.
@export var snap_to_navmesh: bool = true

## Everything this spawner made, oldest first (dead ones included).
var spawned_creatures: Array[Creature] = []
## Random source for picks and placement; seed it for repeatable spawns.
var rng := RandomNumberGenerator.new()

## The templates, in order: each a [Dictionary] with [code]scene[/code]
## (PackedScene) or [code]data[/code] (CharacterData), and [code]weight[/code].
var _templates: Array[Dictionary] = []
var _templates_taken: bool = false
## Seconds left on each spawn waiting to happen.
var _queue: Array[float] = []
var _next_index: int = 0
var _started: bool = false


func _enter_tree() -> void:
	# Children enter the tree after their parent, so the placeholders are
	# taken out here before any of them becomes ready (no brain, no body).
	if not Engine.is_editor_hint() and not _templates_taken:
		_take_templates()


func _ready() -> void:
	if spawn_on_ready:
		start()


func _physics_process(delta: float) -> void:
	tick(delta)


## Counts down the waiting spawns and makes the due ones. Called from
## _physics_process; tests call it directly.
func tick(delta: float) -> void:
	if _queue.is_empty():
		return
	for i in _queue.size():
		_queue[i] -= delta
	_spawn_due()


## Begins spawning: queues the first [member max_alive]. Does nothing the
## second time.
func start() -> void:
	if _started:
		return
	_started = true
	for i in max_alive:
		_queue.append(spawn_delay * i if stagger_initial else 0.0)
	_spawn_due()


## Builds one creature from the next template and places it, whatever the
## limits say. Returns null when there are no templates.
func spawn() -> Creature:
	if _templates.is_empty():
		push_warning("Spawner %s has nothing to spawn" % name)
		return null
	var creature := _build(_pick_template())
	var facing_component := creature.get_node_or_null(^"FacingComponent") as FacingComponent
	if facing_component != null:
		facing_component.facing = facing
	creature.position = _pick_offset()
	add_child(creature)
	spawned_creatures.append(creature)
	creature.health.died.connect(_on_creature_died, CONNECT_ONE_SHOT)
	spawned.emit(creature)
	return creature


## The last creature spawned, or null.
func get_creature() -> Creature:
	return spawned_creatures.back() if not spawned_creatures.is_empty() else null


## Its creatures that are still alive.
func get_alive() -> Array[Creature]:
	var alive: Array[Creature] = []
	for creature in spawned_creatures:
		if is_instance_valid(creature) and not creature.health.is_dead():
			alive.append(creature)
	return alive


## True while it may make more (under [member max_spawned]).
func can_spawn_more() -> bool:
	return max_spawned <= 0 or spawned_creatures.size() < max_spawned


func get_template_count() -> int:
	return _templates.size()


## Spawns waiting to happen (the first batch or replacements).
func get_pending_count() -> int:
	return _queue.size()


## Takes the creatures placed under it out of the tree and keeps them as
## scenes, and adds [member character_data].
func _take_templates() -> void:
	_templates_taken = true
	for child in get_children():
		if not child is Creature:
			continue
		remove_child(child)
		var weight: float = child.get_meta(WEIGHT_META, 1.0)
		_templates.append({"scene": _pack(child), "weight": weight})
		child.free()
	if character_data != null:
		_templates.append({"data": character_data, "weight": 1.0})


## The placeholder as a scene, with every change made to it in the editor.
func _pack(placeholder: Node) -> PackedScene:
	# Pack keeps the nodes the placeholder owns; it saves as an instance of
	# its own scene with its edits, like the level does.
	placeholder.owner = null
	var scene := PackedScene.new()
	var error := scene.pack(placeholder)
	assert(error == OK, "Spawner %s could not pack %s" % [name, placeholder.name])
	return scene


func _build(template: Dictionary) -> Creature:
	if template.has("scene"):
		return (template["scene"] as PackedScene).instantiate() as Creature
	return (template["data"] as CharacterData).instantiate()


func _pick_template() -> Dictionary:
	if order == Order.RANDOM and _templates.size() > 1:
		var weights := PackedFloat32Array()
		for template in _templates:
			weights.append(maxf(template["weight"], 0.0))
		var index := rng.rand_weighted(weights)
		if index >= 0:
			return _templates[index]
	var template := _templates[_next_index % _templates.size()]
	_next_index += 1
	return template


## Where the next one goes, relative to the marker.
func _pick_offset() -> Vector3:
	if spread_radius <= 0.0:
		return Vector3.ZERO
	var alive := get_alive()
	var best := Vector3.ZERO
	var best_gap := -1.0
	for i in PLACEMENT_TRIES:
		var point := _snap(global_position + _random_in_circle(spread_radius))
		var gap := _distance_to_nearest(point, alive)
		if gap >= min_separation:
			return to_local(point)
		if gap > best_gap:
			best_gap = gap
			best = point
	return to_local(best)


func _random_in_circle(radius: float) -> Vector3:
	var angle := rng.randf() * TAU
	var distance := sqrt(rng.randf()) * radius
	return Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)


## The closest point on the navigation mesh, or [param point] when there is
## no mesh (yet).
func _snap(point: Vector3) -> Vector3:
	if not snap_to_navmesh or not is_inside_tree():
		return point
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return point
	if NavigationServer3D.map_get_regions(map).is_empty():
		return point
	return NavigationServer3D.map_get_closest_point(map, point)


func _distance_to_nearest(point: Vector3, others: Array[Creature]) -> float:
	var nearest := INF
	for other in others:
		nearest = minf(nearest, point.distance_to(other.global_position))
	return nearest


## Makes the queued spawns whose time has come, while the limits allow.
func _spawn_due() -> void:
	if _templates.is_empty():
		_queue.clear()
		return
	var alive := get_alive().size()
	var i := 0
	while i < _queue.size():
		if not can_spawn_more():
			_queue.clear()
			return
		if _queue[i] <= 0.0 and alive < max_alive:
			_queue.remove_at(i)
			spawn()
			alive += 1
		else:
			i += 1


func _on_creature_died() -> void:
	if respawn_on_death and can_spawn_more():
		_queue.append(spawn_delay)
		_spawn_due()
