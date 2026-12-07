extends Node
## Plays the hit-direction cases (see capture_hit_directions.gd): a victim
## void facing +X takes a blow from an attacker void standing on one side.

const VOID_SCENE := "res://entities/void_creature/void_creature.tscn"
const SWORD := "res://items/weapons/generic_sword.tres"
const DAGGER := "res://items/weapons/generic_dagger.tres"
const FISTS := "res://items/weapons/fists.tres"
const FRAME_STEP := 2
## Camera from the victim: high and to the front-right, so every side reads.
const CAMERA_OFFSET := Vector3(2.2, 2.6, 3.6)
const LOOK_HEIGHT := 0.8
## Side -> where the attacker stands, the victim facing +X (its left is -Z).
const SIDES := {
	"front": Vector3(1.15, 0, 0),
	"back": Vector3(-1.15, 0, 0),
	"left": Vector3(0, 0, -1.15),
	"right": Vector3(0, 0, 1.15),
}

var out_dir: String = "user://hit_capture"
var only: Array = []

var _world: Node3D
var _camera: Camera3D
var _victim: CharacterBody3D
var _victim_brain: EntityController
var _attacker: CharacterBody3D
var _brain: EntityController
var _recording: String = ""
var _frame: int = 0
var _saved: int = 0


func _ready() -> void:
	RenderingServer.frame_post_draw.connect(_on_frame_drawn)
	_run.call_deferred()


func _cases() -> Dictionary:
	var cases := {}
	for side: String in SIDES:
		cases["light_" + side] = _blow.bind(side, "sword", false, 1)
		cases["heavy_" + side] = _blow.bind(side, "sword", true, 1)
	cases["high_left"] = _blow.bind("left", "fists", false, 1)
	cases["high_front"] = _blow.bind("front", "fists", false, 1)
	cases["low_front"] = _blow.bind("front", "dual", false, 2)
	cases["low_right"] = _blow.bind("right", "dual", false, 2)
	return cases


func _run() -> void:
	var cases := _cases()
	for case_name: String in cases:
		if not only.is_empty() and case_name not in only:
			continue
		await _setup()
		DirAccess.make_dir_recursive_absolute(out_dir.path_join(case_name))
		_frame = 0
		_saved = 0
		await cases[case_name].call(case_name)
		_recording = ""
		print("captured %s: %d frames" % [case_name, _saved])
	get_tree().quit()


func _setup() -> void:
	if _world != null:
		_world.queue_free()
		await get_tree().process_frame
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
	for x in range(-6, 7):
		for z in range(-6, 7):
			var dot := MeshInstance3D.new()
			dot.mesh = BoxMesh.new()
			(dot.mesh as BoxMesh).size = Vector3(0.05, 0.01, 0.05)
			dot.position = Vector3(x * 0.5, 0.005, z * 0.5)
			_world.add_child(dot)
	_camera = Camera3D.new()
	_camera.fov = 40.0
	_world.add_child(_camera)
	_camera.make_current()
	_camera.global_position = Vector3.UP * LOOK_HEIGHT + CAMERA_OFFSET
	_camera.look_at(Vector3.UP * LOOK_HEIGHT)
	_victim = _spawn(Vector3.ZERO)
	_victim_brain = _victim.get(&"controller")
	_victim_brain.aim_override = Vector3.RIGHT
	var health: HealthComponent = _victim.get(&"health")
	health.max_health = 100000.0
	health.reset()
	_attacker = _spawn(Vector3(0, 0, 6))
	_brain = _attacker.get(&"controller")
	await _wait(0.4)


func _spawn(at: Vector3) -> CharacterBody3D:
	var body: CharacterBody3D = (load(VOID_SCENE) as PackedScene).instantiate()
	var brain := EntityController.new()
	brain.name = "Controller"
	body.add_child(brain)
	body.set(&"controller", brain)
	brain.move_override = Vector2.ZERO
	brain.attack_override = false
	brain.block_override = false
	brain.toggle_weapon_override = false
	brain.aim_override = Vector3.RIGHT
	_world.add_child(body)
	body.global_position = at
	return body


func _on_frame_drawn() -> void:
	if _recording == "":
		return
	_frame += 1
	if _frame % FRAME_STEP != 0:
		return
	var image := get_viewport().get_texture().get_image()
	image.save_png(out_dir.path_join(_recording).path_join("%03d.png" % _saved))
	_saved += 1


func _wait(seconds: float) -> void:
	for i in maxi(roundi(seconds * 60.0), 1):
		await get_tree().process_frame


## The attacker steps up on [param side] with [param loadout] and lands its
## [param presses]-th blow (light, or [param heavy] charged); the last one is
## recorded.
func _blow(case_name: String, side: String, loadout: String, heavy: bool, presses: int) -> void:
	var weapon: WeaponComponent = _attacker.get(&"weapon")
	match loadout:
		"sword":
			weapon.equip(load(SWORD))
		"fists":
			weapon.equip(load(FISTS))
		"dual":
			weapon.equip(load(SWORD))
			(_attacker.get(&"off_hand") as OffHandComponent).equip_weapon(load(DAGGER))
	await _wait(0.1)
	if loadout != "fists":
		_attacker.get(&"weapon_visual").draw(false)
	var spot: Vector3 = SIDES[side]
	_attacker.global_position = spot
	_brain.aim_override = -spot.normalized()
	await _wait(0.6)
	for press in presses:
		var last := press == presses - 1
		if last:
			# Put the victim back where it started before the recorded blow.
			_victim.global_position = Vector3.ZERO
			(_victim.get(&"movement") as MovementComponent).clear_knockback()
			_attacker.global_position = spot
			await _wait(0.5)
			_recording = case_name
			await _wait(0.15)
		_brain.attack_override = true
		var charge: float = (weapon.get_active_weapon().heavy_charge_time + 0.05) if heavy else 0.05
		await _wait(charge)
		_brain.attack_override = false
		await _wait(1.5 if last else 0.35)
