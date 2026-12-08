extends Node
## Plays scripted scenarios on a lone void and saves every 4th frame.
## Started by capture_void_animations.gd (see there for the command line).
## Extra arguments dress the void: wear=<item id>[,<item id>...] (EquipmentData
## in items/equipment/), female (the female body), hood_up, back (the camera
## looks from behind the void's shoulder, for capes), above (it looks down
## from above the head).

const VOID_SCENE := "res://entities/void_creature/void_creature.tscn"
const SWORD := "res://items/weapons/generic_sword.tres"
const SHIELD := "res://items/shields/wooden_shield.tres"
const DAGGER := "res://items/weapons/generic_dagger.tres"
const SPEAR := "res://items/weapons/generic_spear.tres"
const HALBERD := "res://items/weapons/generic_halberd.tres"
## Saved frames per second of game time (the run is at --fixed-fps 60).
const FRAME_STEP := 4
## Where the camera sits, from the void, and where it looks.
const CAMERA_OFFSET := Vector3(1.5, 1.2, 2.1)
const LOOK_HEIGHT := 0.9

var out_dir: String = "user://anim_capture"
var only: Array = []
## Clothing worn in every scenario (item ids), the female body, hood up.
var wear: PackedStringArray = []
var female: bool = false
var hood_up: bool = false
## The camera looks from behind instead of in front.
var back: bool = false
## The camera looks down from above head height.
var above: bool = false

var _camera_offset: Vector3 = CAMERA_OFFSET
## Bone the camera looks at instead of the body ("" = the body).
var _track_bone: String = ""
var _world: Node3D
var _camera: Camera3D
var _void: CharacterBody3D
var _controller: EntityController
var _recording: String = ""
var _frame: int = 0
var _saved: int = 0


func _ready() -> void:
	RenderingServer.frame_post_draw.connect(_on_frame_drawn)
	_run.call_deferred()


func _run() -> void:
	var rest: Array = []
	for arg: String in only:
		if arg.begins_with("wear="):
			wear = arg.trim_prefix("wear=").split(",", false)
		elif arg == "female":
			female = true
		elif arg == "hood_up":
			hood_up = true
		elif arg == "back":
			back = true
		elif arg == "above":
			above = true
		else:
			rest.append(arg)
	only = rest
	var scenarios := {
		"idle": _idle,
		"jog_start_stop": _jog_start_stop,
		"strafe_diagonal": _strafe_diagonal,
		"turn_on_spot": _turn_on_spot,
		"draw_sheathe": _draw_sheathe,
		"sword_combo": _sword_combo,
		"sword_heavy": _sword_heavy,
		"sword_jog_attack": _sword_jog_attack,
		"punches": _punches,
		"shield_block": _shield_block,
		"parry": _parry,
		"hit_reactions": _hit_reactions,
		"dagger_combo": _dagger_combo,
		"sword_shield_combo": _sword_shield_combo,
		"dual_combo": _dual_combo,
		"shield_blocked_hits": _shield_blocked_hits,
		"dual_heavy": _dual_heavy,
		"dual_closeup": _dual_closeup,
		"sword_shield_heavy": _sword_shield_heavy,
		"dagger_heavy": _dagger_heavy,
		"stun": _stun,
		"jog_unarmed": _jog_attacks.bind(""),
		"jog_sword": _jog_attacks.bind("sword"),
		"jog_dagger": _jog_attacks.bind("dagger"),
		"jog_shield": _jog_attacks.bind("shield"),
		"run_sword_shield": _run_sword_shield,
		"jog_dual": _jog_attacks.bind("dual"),
		"draw_dagger": _draw_sheathe_with.bind("dagger"),
		"draw_shield": _draw_sheathe_with.bind("shield"),
		"draw_dual": _draw_sheathe_with.bind("dual"),
		"sword_idle": _sword_idle,
		"sword_jog": _sword_jog,
		"sheathed_jog": _sheathed_jog,
		"grip_closeup": _grip_closeup,
		"block_look_around": _block_look_around,
		"jabs": _jabs,
		"fist_parry": _fist_parry,
		"side_idle": _side_idle,
		"heavies": _heavies,
		"spear_attacks": _polearm_attacks.bind(SPEAR, false),
		"halberd_attacks": _polearm_attacks.bind(HALBERD, false),
		"spear_attacks_front": _polearm_attacks.bind(SPEAR, true),
		"halberd_attacks_front": _polearm_attacks.bind(HALBERD, true),
	}
	# raw_<clip>: one clip straight on the model (combat library name, or a
	# path under animations/ given as raw_<folder>~<file> without .res).
	for arg: String in only:
		if arg.begins_with("gait_"):
			scenarios[arg] = _probe_gait.bind(StringName(arg.trim_prefix("gait_")), false)
		if arg.begins_with("gaitraw_"):
			scenarios[arg] = _probe_gait.bind(StringName(arg.trim_prefix("gaitraw_")), true)
		if arg.begins_with("jogwith_"):
			scenarios[arg] = _jog_with.bind(arg.trim_prefix("jogwith_"), false)
		if arg.begins_with("jogsword_"):
			scenarios[arg] = _jog_with.bind(arg.trim_prefix("jogsword_"), true)
		if arg.begins_with("idlesword_"):
			scenarios[arg] = _idle_with.bind(arg.trim_prefix("idlesword_"))
		if arg.begins_with("shieldprobe_"):
			scenarios[arg] = _shield_probe.bind(StringName(arg.trim_prefix("shieldprobe_")))
		if arg.begins_with("raw_"):
			scenarios[arg] = _raw.bind(arg.trim_prefix("raw_").replace("~", "/"))
	for scenario_name: String in scenarios:
		if not only.is_empty() and scenario_name not in only and not (only == ["front"]):
			continue
		await _setup()
		_recording = scenario_name
		_saved = 0
		DirAccess.make_dir_recursive_absolute(out_dir.path_join(scenario_name))
		await scenarios[scenario_name].call()
		_recording = ""
		print("captured %s: %d frames" % [scenario_name, _saved])
	get_tree().quit()


# --- Stage ------------------------------------------------------------------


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
	# A grid of markers so movement reads against the floor.
	for x in range(-10, 11, 2):
		for z in range(-10, 11, 2):
			var dot := MeshInstance3D.new()
			dot.mesh = BoxMesh.new()
			(dot.mesh as BoxMesh).size = Vector3(0.06, 0.01, 0.06)
			dot.position = Vector3(x, 0.005, z)
			_world.add_child(dot)

	_camera = Camera3D.new()
	_camera.fov = 50.0
	_world.add_child(_camera)
	_camera.make_current()

	_void = (load(VOID_SCENE) as PackedScene).instantiate()
	_controller = EntityController.new()
	_controller.name = "Controller"
	_void.add_child(_controller)
	_void.set(&"controller", _controller)
	if female:
		_void.set(&"data", load("res://entities/void_creature/generic_void_female.tres"))
	_world.add_child(_void)
	if female:
		_void.call(&"apply_data")
	var clothing: Node = _void.get(&"clothing")
	clothing.hood_up = hood_up
	for id in wear:
		var item := load("res://items/equipment/%s.tres" % id) as EquipmentData
		clothing.set_worn(item.slot, item)
	# "front" among the scenario names: the void faces the camera.
	_controller.aim_override = (
		Vector3(CAMERA_OFFSET.x, 0, CAMERA_OFFSET.z).normalized() if "front" in only else Vector3.RIGHT
	)
	_controller.move_override = Vector2.ZERO
	_controller.attack_override = false
	_controller.block_override = false
	_controller.toggle_weapon_override = false
	await _wait(0.6)


func _process(_delta: float) -> void:
	if _camera != null and _void != null and is_instance_valid(_void):
		var at := _void.global_position + Vector3.UP * LOOK_HEIGHT
		var offset := _camera_offset
		if back:
			offset.x = -offset.x
		if above:
			offset.y += 1.4
		if _track_bone != "":
			var m: PixelModel = _void.get(&"visual")
			var skeleton := m.get_simulation_skeleton()
			var bone := skeleton.find_bone(_track_bone)
			if bone >= 0:
				at = skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
				_camera.global_position = at + offset
				_camera.look_at(at)
				return
		_camera.global_position = at + offset - Vector3.UP * LOOK_HEIGHT
		_camera.look_at(at)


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


## Walks the void along world direction [param direction] (length = speed 0..1).
func _move(direction: Vector3) -> void:
	var flat := Vector2(direction.x, direction.z).rotated(_camera.global_rotation.y)
	_controller.move_override = flat


func _tap_attack(hold: float = 0.05) -> void:
	_controller.attack_override = true
	await _wait(hold)
	_controller.attack_override = false


func _equip_sword(drawn: bool, shield: bool = false) -> void:
	_void.get(&"weapon").equip(load(SWORD))
	if shield:
		_void.get(&"off_hand").equip(load(SHIELD))
	await _wait(0.1)
	if drawn:
		_void.get(&"weapon_visual").draw(false)
	await _wait(0.4)


# --- Scenarios --------------------------------------------------------------


## A polearm drawn: two light thrusts, then a held heavy. [param front]: the
## void faces partly toward the camera (from its front right).
func _polearm_attacks(path: String, front: bool) -> void:
	# Pulled back so the whole pole stays in frame.
	_camera_offset = CAMERA_OFFSET * 1.45
	if front:
		var toward := Vector3(CAMERA_OFFSET.x, 0, CAMERA_OFFSET.z).normalized()
		_controller.aim_override = toward.rotated(Vector3.UP, deg_to_rad(35.0))
		await _wait(1.2)
	var data := load(path) as WeaponData
	var skills: Array[StringName] = [data.required_skill]
	_void.get(&"weapon").known_skills = skills
	_void.get(&"weapon").equip(data)
	await _wait(0.1)
	_void.get(&"weapon_visual").draw(false)
	await _wait(0.6)
	for i in 2:
		await _tap_attack()
		await _wait(0.85)
	await _tap_attack(0.9)
	await _wait(1.3)
	_camera_offset = CAMERA_OFFSET


func _idle() -> void:
	await _wait(4.0)


func _jog_start_stop() -> void:
	await _wait(0.4)
	_move(Vector3.RIGHT)
	await _wait(1.6)
	_move(Vector3.ZERO)
	await _wait(1.2)


func _strafe_diagonal() -> void:
	_move(Vector3.BACK)
	await _wait(1.0)
	_move(Vector3(1, 0, 1).normalized())
	await _wait(1.0)
	_move(Vector3(-1, 0, 0))
	await _wait(1.0)
	_move(Vector3.ZERO)
	await _wait(0.8)


func _turn_on_spot() -> void:
	await _wait(0.3)
	_controller.aim_override = Vector3.LEFT
	await _wait(1.0)
	_controller.aim_override = Vector3.BACK
	await _wait(1.0)


func _draw_sheathe() -> void:
	await _equip_sword(false)
	_void.get(&"weapon_visual").toggle()
	await _wait(1.6)
	_void.get(&"weapon_visual").toggle()
	await _wait(1.6)


## Jogging forward: two light attacks and a heavy (with a shield, then a
## block held on the move). [param loadout]: "" (fists), sword, dagger,
## shield (sword and shield) or dual (sword and off-hand dagger).
func _jog_attacks(loadout: String) -> void:
	match loadout:
		"sword":
			await _equip_sword(true)
		"shield":
			await _equip_sword(true, true)
		"dagger":
			await _equip_dagger()
		"dual":
			await _equip_dual()
	_move(Vector3.RIGHT)
	await _wait(0.6)
	for i in 2:
		await _tap_attack()
		await _wait(0.75)
	await _tap_attack(0.8)
	await _wait(1.0)
	if loadout == "shield":
		_controller.block_override = true
		await _wait(1.2)
		_controller.block_override = false
	_move(Vector3.ZERO)
	await _wait(0.6)


## Sword and shield drawn, a steady run at walk speed, then a stop: the
## armed jog's cadence and lean.
func _run_sword_shield() -> void:
	await _equip_sword(true, true)
	_move(Vector3.RIGHT)
	await _wait(3.0)
	_move(Vector3.ZERO)
	await _wait(0.8)


## Draw, then sheathe, through the game's own flow. Dual: the sword draws,
## then the off-hand dagger; sheathing puts the dagger away first.
func _draw_sheathe_with(loadout: String) -> void:
	match loadout:
		"dagger":
			_void.get(&"weapon").equip(load(DAGGER))
		"shield":
			_void.get(&"weapon").equip(load(SWORD))
			_void.get(&"off_hand").equip(load(SHIELD))
		"dual":
			await _equip_dual(false)
	await _wait(0.5)
	_void.get(&"weapon_visual").toggle()
	await _wait(2.6 if loadout == "dual" else 1.6)
	_void.get(&"weapon_visual").toggle()
	await _wait(2.8 if loadout == "dual" else 1.6)


func _sword_combo() -> void:
	await _equip_sword(true)
	for i in 3:
		await _tap_attack()
		await _wait(0.9)
	await _wait(0.6)


func _sword_heavy() -> void:
	await _equip_sword(true)
	await _tap_attack(1.0)
	await _wait(1.4)


func _sword_jog_attack() -> void:
	await _equip_sword(true)
	_move(Vector3.RIGHT)
	await _wait(0.5)
	await _tap_attack()
	await _wait(0.6)
	await _tap_attack()
	await _wait(0.6)
	_move(Vector3.ZERO)
	await _wait(0.8)


func _punches() -> void:
	for i in 2:
		await _tap_attack()
		await _wait(0.45)
	await _tap_attack(0.8)
	await _wait(1.2)


func _shield_block() -> void:
	await _equip_sword(true, true)
	_controller.block_override = true
	await _wait(1.4)
	_controller.block_override = false
	await _wait(1.0)


func _parry() -> void:
	await _equip_sword(true)
	_controller.block_override = true
	await _wait(0.15)
	_controller.block_override = false
	await _wait(1.2)


## Guard up, then a light and a heavy blow land on the shield.
func _shield_blocked_hits() -> void:
	await _equip_sword(true, true)
	_controller.block_override = true
	await _wait(0.6)
	var source := Node3D.new()
	_world.add_child(source)
	source.global_position = _void.global_position + Vector3.RIGHT
	for heavy in [false, true]:
		var hit := HitData.new()
		hit.amount = 1.0
		hit.is_heavy = heavy
		hit.source = source
		_void.get(&"hurtbox").receive_hit(hit)
		await _wait(0.9)
	_controller.block_override = false
	await _wait(0.5)


func _sword_shield_combo() -> void:
	await _equip_sword(true, true)
	for i in 3:
		await _tap_attack()
		await _wait(0.9)
	await _wait(0.6)


func _sword_shield_heavy() -> void:
	await _equip_sword(true, true)
	await _tap_attack(1.0)
	await _wait(1.4)


## Sword in the right hand and the dagger in the off hand (dual wielding):
## drawn, both in hand, unless [param drawn] is false.
func _equip_dual(drawn: bool = true) -> void:
	_void.get(&"weapon").equip(load(SWORD))
	_void.get(&"off_hand").equip_weapon(load(DAGGER))
	await _wait(0.1)
	if drawn:
		_void.get(&"weapon_visual").draw(false)
	await _wait(0.4)


## The sword drawn, standing at ease, then after a swing (combat stance).
func _sword_idle() -> void:
	await _equip_sword(true)
	await _wait(2.5)


## Jogging straight on with the sword in hand, then stopping.
func _sword_jog() -> void:
	await _equip_sword(true)
	_move(Vector3.RIGHT)
	await _wait(2.2)
	_move(Vector3.ZERO)
	await _wait(0.8)


## Jogs with the sword sheathed on the hip: the bare jog under a holstered
## weapon. Forward away from the camera, then across it.
func _sheathed_jog() -> void:
	await _equip_sword(false)
	_camera_offset = Vector3(0.0, 0.5, 1.6)
	_controller.aim_override = Vector3.FORWARD
	_move(Vector3.FORWARD)
	await _wait(2.0)
	_camera_offset = Vector3(0.0, 0.3, 1.8)
	_controller.aim_override = Vector3.RIGHT
	_move(Vector3.RIGHT)
	await _wait(2.0)
	_move(Vector3.ZERO)
	await _wait(0.4)
	_camera_offset = CAMERA_OFFSET


## Close on the sword hand: the fingers around the grip.
func _grip_closeup() -> void:
	_camera_offset = Vector3(0.05, -0.15, 0.4)
	_track_bone = "RightHand"
	await _equip_sword(true)
	# A pale skin so the fingers read against the hilt.
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.85, 0.75, 0.7)
	for node in _void.get(&"visual").find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.get_parent() is Skeleton3D and mesh.skin != null:
			mesh.material_override = skin
	await _wait(1.0)
	await _tap_attack()
	await _wait(0.8)
	_track_bone = ""
	_camera_offset = CAMERA_OFFSET


## Shield up, then the aim sweeps left and right (the player looking around
## with block held): the guard must stay square to the facing.
func _block_look_around() -> void:
	await _equip_sword(true, true)
	_controller.block_override = true
	await _wait(0.6)
	for degrees: float in [60.0, 120.0, 60.0, 0.0, -60.0, 0.0]:
		_controller.aim_override = Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(degrees))
		await _wait(0.6)
	_controller.block_override = false
	await _wait(0.5)


## Bare hands: a block press (the swat, then the guard held), twice.
func _fist_parry() -> void:
	await _wait(0.5)
	for i in 2:
		_controller.block_override = true
		await _wait(0.9)
		_controller.block_override = false
		await _wait(0.7)


## Bare hands: two held heavy punches (a right hook, then a left).
func _heavies() -> void:
	await _wait(0.4)
	for i in 2:
		await _tap_attack(0.7)
		await _wait(1.1)


## Side-on, close: the generic idle.
func _side_idle() -> void:
	_camera_offset = Vector3(0.0, 0.0, 2.4)
	await _wait(2.0)
	_camera_offset = CAMERA_OFFSET


## Unarmed light attacks only, tapped in a row.
func _jabs() -> void:
	for i in 4:
		await _tap_attack()
		await _wait(0.5)
	await _wait(0.5)


## Close on the hands: the off-hand dagger's grip, idle then one swing.
func _dual_closeup() -> void:
	_camera_offset = Vector3(0.0, -0.25, 1.1)
	_controller.aim_override = Vector3.BACK
	await _equip_dual()
	await _wait(0.6)
	await _tap_attack()
	await _wait(0.8)
	_camera_offset = CAMERA_OFFSET


func _dual_combo() -> void:
	await _equip_dual()
	for i in 2:
		await _tap_attack()
		await _wait(0.7)
	await _wait(0.4)


func _dual_heavy() -> void:
	await _equip_dual()
	await _tap_attack(0.9)
	await _wait(1.2)


func _equip_dagger() -> void:
	_void.get(&"weapon").equip(load(DAGGER))
	await _wait(0.1)
	_void.get(&"weapon_visual").draw(false)
	await _wait(0.4)


func _dagger_combo() -> void:
	await _equip_dagger()
	for i in 3:
		await _tap_attack()
		await _wait(0.7)
	await _wait(0.4)


func _dagger_heavy() -> void:
	await _equip_dagger()
	await _tap_attack(0.9)
	await _wait(1.2)


## Light blows from the front, back, left and right (the void faces +X).
func _hit_reactions() -> void:
	var source := Node3D.new()
	_world.add_child(source)
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		source.global_position = _void.global_position + side
		var hit := HitData.new()
		hit.amount = 1.0
		hit.source = source
		_void.get(&"hurtbox").receive_hit(hit)
		await _wait(0.8)


func _stun() -> void:
	_void.get(&"stun").stun(1.5)
	await _wait(2.0)


## Jogs straight on with a candidate clip (paragon/source/built/<clip>.res)
## as the forward jog, side-on to the camera, with the sword in hand if
## [param sword] (its armed idle off, so the arm is the clip's own).
func _jog_with(clip: String, sword: bool) -> void:
	var m: PixelModel = _void.get(&"visual")
	var library := m.locomotion.duplicate() as AnimationLibrary
	var anim := load(
		"res://assets/characters/void_creature/animations/paragon/source/built/%s.res" % clip
	) as Animation
	library.remove_animation(&"jog_forward")
	library.add_animation(&"jog_forward", anim)
	m.locomotion = library
	if sword:
		await _equip_sword(true)
		m.set_armed_idle(&"")
	_camera_offset = Vector3(0.0, 0.0, 3.0)
	_controller.aim_override = Vector3.RIGHT
	_move(Vector3.RIGHT)
	await _wait(2.4)
	_move(Vector3.ZERO)
	await _wait(0.5)
	_camera_offset = CAMERA_OFFSET


## Stands with the sword drawn on a candidate idle (source/built/<clip>.res),
## the armed idle off so the whole body is the clip's.
func _idle_with(clip: String) -> void:
	var m: PixelModel = _void.get(&"visual")
	var library := m.locomotion.duplicate() as AnimationLibrary
	library.remove_animation(&"idle")
	library.add_animation(&"idle", load(
		"res://assets/characters/void_creature/animations/paragon/source/built/%s.res" % clip
	) as Animation)
	m.locomotion = library
	await _equip_sword(true)
	m.set_armed_idle(&"")
	await _wait(3.0)


## Raises the shield with [param clip] as the guard and prints the shield's
## basis in the skeleton's space (to work out a clip's LEFT_HAND_TURN in
## build_paragon_clips.gd).
func _shield_probe(clip: StringName) -> void:
	await _equip_sword(true, true)
	var shield: ShieldData = (_void.get(&"off_hand") as OffHandComponent).shield.duplicate()
	shield.block_idle_clip = clip
	_void.get(&"off_hand").equip(shield)
	await _wait(0.3)
	_void.get(&"weapon_visual").draw(false)
	await _wait(0.3)
	_controller.block_override = true
	await _wait(1.0)
	var node: Node3D = (_void.get_node("ShieldVisualComponent") as ShieldVisualComponent).get_shield_nodes()[0]
	var skeleton := node.get_parent().get_parent() as Skeleton3D
	var basis := (skeleton.global_basis.inverse() * node.global_basis).orthonormalized()
	print("SHIELD %s %s" % [clip, var_to_str(basis.get_rotation_quaternion())])
	_controller.block_override = false


## Plays one action clip straight on the model, no tree (checks the clip).
func _raw(clip: String) -> void:
	# Sword blows are shown with the sword in hand.
	if "dagger" in clip:
		await _equip_dagger()
	elif "slash" in clip or "sword" in clip or "shield" in clip or "heavy" in clip or "block" in clip:
		await _equip_sword(true, "terra" in clip or "shield" in clip or "sword" in clip)
	var m: PixelModel = _void.get(&"visual")
	for tree in m.get_locomotion_trees():
		tree.active = false
	var model := m.get_locomotion_trees()[1].get_parent()
	var player := AnimationPlayer.new()
	model.add_child(player)
	var library := AnimationLibrary.new()
	var anim: Animation = (
		m.actions.get_animation(clip)
		if m.actions.has_animation(clip)
		else load("res://assets/characters/void_creature/animations/%s.res" % clip)
	)
	library.add_animation(&"clip", anim)
	player.add_animation_library(&"", library)
	player.play(&"clip")
	await _wait(player.current_animation_length + 0.2)



## Prints both feet and the hips (model space) every frame of one
## locomotion clip played straight on the model, to spot a limp
## (gait_<clip> as the game plays it, gaitraw_<clip> as imported).
func _probe_gait(clip: StringName, raw: bool) -> void:
	var m: PixelModel = _void.get(&"visual")
	for tree in m.get_locomotion_trees():
		tree.active = false
	var model := m.get_locomotion_trees()[1].get_parent()
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.add_animation_library(&"", m.locomotion if raw else m._locomotion_clips)
	player.play(clip)
	var skeleton := m.get_simulation_skeleton()
	var bones := ["LeftFoot", "RightFoot", "Hips", "LeftToes", "RightToes"]
	for i in roundi(player.current_animation_length * 2.0 * 60.0):
		await get_tree().process_frame
		var line := "gait %.3f" % player.current_animation_position
		for bone: String in bones:
			var p := skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin
			line += " %s=%.3f,%.3f,%.3f" % [bone, p.x, p.y, p.z]
		print(line)
