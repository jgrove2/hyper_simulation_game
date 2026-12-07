extends Node
## Plays one weapon-contact case (see capture_weapon_contact.gd): an
## attacker void at the origin facing +X strikes what stands in front.

const VOID_SCENE := "res://entities/void_creature/void_creature.tscn"
const WOLF_SCENE := "res://entities/creatures/wolf/wolf.tscn"
const SWORD := "res://items/weapons/generic_sword.tres"
const DAGGER := "res://items/weapons/generic_dagger.tres"
const FISTS := "res://items/weapons/fists.tres"
const SHIELD := "res://items/shields/wooden_shield.tres"
const FRAME_STEP := 2
const LOOK_HEIGHT := 0.9
## Seconds a stretch of swept blade stays drawn.
const TRAIL_TIME := 0.45

var out_dir: String = "user://contact_capture"
var case_name: String = "sword_flesh"
var top_down: bool = false

var _world: Node3D
var _camera: Camera3D
var _attacker: CharacterBody3D
var _brain: EntityController
var _victim: CharacterBody3D
var _recording: bool = false
var _frame: int = 0
var _saved: int = 0
var _trail: MeshInstance3D
var _trail_mesh: ImmediateMesh
## [time, base, tip, live]
var _samples: Array = []
var _time: float = 0.0
var _dots: Array[Node3D] = []


func _ready() -> void:
	RenderingServer.frame_post_draw.connect(_on_frame_drawn)
	_run.call_deferred()


func _run() -> void:
	_build()
	DirAccess.make_dir_recursive_absolute(out_dir.path_join(case_name))
	await _wait(0.3)
	match case_name:
		"sword_flesh":
			await _arm(_attacker, "sword")
			await _place_victim(Vector3(0.95, 0, 0), "void")
			await _record_swings(3, false, 0.95)
		"sword_heavy":
			await _arm(_attacker, "sword")
			await _place_victim(Vector3(0.9, 0, 0), "void")
			await _record_swings(1, true, 0.9)
		"shield_block":
			await _arm(_attacker, "sword")
			await _place_victim(Vector3(1.0, 0, 0), "shield")
			await _record_swings(3, false, 1.0)
		"round_the_shield":
			# The defender guards the front, the attacker comes from its right.
			await _arm(_attacker, "sword")
			await _place_victim(Vector3(0.95, 0, 0), "shield", Vector3(0, 0, -1))
			await _record_swings(2, false, 0.95)
		"parry":
			await _arm(_attacker, "sword")
			await _place_victim(Vector3(1.0, 0, 0), "parry")
			await _record_swings(1, false, 1.0)
		"fists":
			await _arm(_attacker, "fists")
			await _place_victim(Vector3(0.7, 0, 0), "void")
			await _record_swings(3, false, 0.7)
		"wolf":
			await _arm(_attacker, "sword")
			await _place_victim(Vector3(1.0, 0, 0), "wolf")
			await _record_swings(2, false, 1.0)
		"out_of_reach":
			await _arm(_attacker, "sword")
			await _place_victim(Vector3(1.5, 0, 0), "void")
			await _record_swings(2, false, 1.5)
	_recording = false
	print("captured %s: %d frames" % [case_name, _saved])
	get_tree().quit()


func _arm(body: CharacterBody3D, loadout: String) -> void:
	var weapon: WeaponComponent = body.get(&"weapon")
	weapon.known_skills = [&"swords", &"daggers"]
	match loadout:
		"sword":
			weapon.equip(load(SWORD))
		"fists":
			weapon.equip(load(FISTS))
	await _wait(0.1)
	if loadout != "fists":
		body.get(&"weapon_visual").draw(false)
	else:
		body.set(&"fists_up", true)
	await _wait(0.3)


func _place_victim(at: Vector3, kind: String, facing: Vector3 = Vector3.LEFT) -> void:
	if kind == "wolf":
		_victim = (load(WOLF_SCENE) as PackedScene).instantiate()
		_victim.position = at
		_world.add_child(_victim)
		_victim.rotation.y = PI * 0.5
	else:
		_victim = _spawn(at, facing)
		if kind == "shield" or kind == "parry":
			var weapon: WeaponComponent = _victim.get(&"weapon")
			weapon.known_skills = [&"swords"]
			weapon.equip(load(SWORD))
			if kind == "shield":
				(_victim.get(&"off_hand") as OffHandComponent).equip(load(SHIELD))
			await _wait(0.1)
			_victim.get(&"weapon_visual").draw(false)
			await _wait(0.3)
			if kind == "shield":
				(_victim.get(&"controller") as EntityController).block_override = true
		if kind == "parry":
			# Press the guard just before each strike lands.
			var attack: MeleeAttackComponent = _attacker.get(&"attack")
			attack.strike_in.connect(_parry_in)
	var health: HealthComponent = _victim.get(&"health")
	health.max_health = 100000.0
	health.reset()
	var hurtbox: HurtboxComponent = _victim.get(&"hurtbox")
	hurtbox.hit_received.connect(_on_contact)
	hurtbox.hit_parried.connect(func(hit: HitData) -> void: _on_contact(hit, 0.0))
	await _wait(0.5)


func _parry_in(seconds: float) -> void:
	await _wait(maxf(seconds - 0.06, 0.0))
	var brain := _victim.get(&"controller") as EntityController
	brain.block_override = true
	await _wait(0.3)
	brain.block_override = false


func _record_swings(count: int, heavy: bool, distance: float) -> void:
	_recording = true
	await _wait(0.25)
	var weapon: WeaponComponent = _attacker.get(&"weapon")
	for i in count:
		# Keep the spacing: hits push the victim back.
		var push := _victim.get(&"movement") as MovementComponent
		if push != null:
			push.clear_knockback()
		_victim.global_position.x = distance
		_brain.attack_override = true
		var hold: float = (weapon.get_active_weapon().heavy_charge_time + 0.1) if heavy else 0.05
		await _wait(hold)
		_brain.attack_override = false
		await _wait(0.75 if not heavy else 1.2)
	await _wait(0.4)


func _on_contact(hit: HitData, _damage: float) -> void:
	if not hit.has_contact:
		return
	var dot := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.035
	sphere.height = 0.07
	dot.mesh = sphere
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color.WHITE
	material.no_depth_test = true
	dot.material_override = material
	_world.add_child(dot)
	dot.global_position = hit.contact_point
	_dots.append(dot)
	get_tree().create_timer(0.8).timeout.connect(dot.queue_free)


func _physics_process(delta: float) -> void:
	if _attacker == null:
		return
	_time += delta
	var hitbox: HitboxComponent = _attacker.get(&"hitbox")
	var live := hitbox.is_swinging()
	for segment in hitbox.get_segments():
		_samples.append([_time, segment[0], segment[1], live])
	while not _samples.is_empty() and _time - (_samples[0][0] as float) > TRAIL_TIME:
		_samples.pop_front()
	_draw_trail()


func _draw_trail() -> void:
	_trail_mesh.clear_surfaces()
	if _samples.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, _samples.size()):
		var a: Array = _samples[i - 1]
		var b: Array = _samples[i]
		if (b[0] as float) - (a[0] as float) > 0.05:
			continue
		var age := clampf((_time - (b[0] as float)) / TRAIL_TIME, 0.0, 1.0)
		var color := Color(1.0, 0.15, 0.1, 0.55 * (1.0 - age)) if b[3] else Color(1, 1, 1, 0.18 * (1.0 - age))
		for p: Vector3 in [a[1], a[2], b[2], a[1], b[2], b[1]]:
			_trail_mesh.surface_set_color(color)
			_trail_mesh.surface_add_vertex(p)
	_trail_mesh.surface_end()


func _build() -> void:
	_world = Node3D.new()
	add_child(_world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.66, 0.72)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	_world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.shadow_enabled = true
	_world.add_child(sun)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(60, 1, 60)
	shape.position.y = -0.5
	floor_body.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(60, 60)
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.5, 0.53, 0.5)
	floor_mesh.material_override = floor_material
	floor_body.add_child(floor_mesh)
	_world.add_child(floor_body)
	_trail_mesh = ImmediateMesh.new()
	_trail = MeshInstance3D.new()
	_trail.mesh = _trail_mesh
	var trail_material := StandardMaterial3D.new()
	trail_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trail_material.vertex_color_use_as_albedo = true
	trail_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail.material_override = trail_material
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world.add_child(_trail)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_world.add_child(_camera)
	_camera.make_current()
	var centre := Vector3(0.5, LOOK_HEIGHT, 0)
	if top_down:
		_camera.global_position = centre + Vector3(0, 4.5, 0.01)
	else:
		_camera.global_position = centre + Vector3(0.6, 1.9, 3.8)
	_camera.look_at(centre)
	_attacker = _spawn(Vector3.ZERO, Vector3.RIGHT)
	_brain = _attacker.get(&"controller")


func _spawn(at: Vector3, aim: Vector3) -> CharacterBody3D:
	var body: CharacterBody3D = (load(VOID_SCENE) as PackedScene).instantiate()
	var brain := EntityController.new()
	brain.name = "Controller"
	body.add_child(brain)
	body.set(&"controller", brain)
	brain.move_override = Vector2.ZERO
	brain.attack_override = false
	brain.block_override = false
	brain.toggle_weapon_override = false
	brain.aim_override = aim
	# Placed before it enters the world: spawned on top of another body the
	# physics would push one onto the other's head.
	body.position = at
	_world.add_child(body)
	return body


func _on_frame_drawn() -> void:
	if not _recording:
		return
	_frame += 1
	if _frame % FRAME_STEP != 0:
		return
	var image := get_viewport().get_texture().get_image()
	image.save_png(out_dir.path_join(case_name).path_join("%03d.png" % _saved))
	_saved += 1


func _wait(seconds: float) -> void:
	for i in maxi(roundi(seconds * 60.0), 1):
		await get_tree().physics_frame
