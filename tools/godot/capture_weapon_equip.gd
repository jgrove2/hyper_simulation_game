extends SceneTree
## Screenshots of a void holding a weapon: sheathed (from behind and the
## side) and drawn (from the front and the side), for checking where a
## weapon's model sits. Needs a window (headless renders nothing):
##
##   timeout 120 $GODOT_BIN --path . --fixed-fps 30 \
##     -s res://tools/godot/capture_weapon_equip.gd -- <weapon.tres> <out_dir>
##
## Writes <out_dir>/<weapon id>_<view>.png. Every path ends in quit(), and a
## timer quits if a script error stalls it.

const VOID := "res://entities/void_creature/void_creature.tscn"
const SIZE := Vector2i(720, 720)
const SETTLE_FRAMES := 45
## view -> [drawn, yaw around the void in degrees (0 = in front), distance m].
const VIEWS := {
	"sheathed_back": [false, 180.0, 2.6],
	"sheathed_side": [false, 120.0, 2.6],
	"drawn_front": [true, 20.0, 2.6],
	"drawn_side": [true, 80.0, 2.6],
	"hand_front": [true, 0.0, 0.9, true],
	"hand_side": [true, 90.0, 0.9, true],
	"hand_back": [true, 180.0, 0.9, true],
	"hand_top": [true, 90.0, 0.9, true, 70.0],
}

var _weapon_path := "res://items/weapons/generic_spear.tres"
var _out := "user://weapon_equip_capture"
var _camera: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_weapon_path = args[0]
	if args.size() > 1:
		_out = args[1]
	root.size = SIZE
	create_timer(100.0).timeout.connect(quit.bind(1))
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(_out)
	var stage := Node3D.new()
	root.add_child(stage)
	_add_set(stage)
	var body: Node3D = load(VOID).instantiate()
	stage.add_child(body)
	var weapon: Resource = load(_weapon_path)
	body.get("weapon").equip(weapon)
	var visual: Node = body.get_node("WeaponVisualComponent")
	for i in SETTLE_FRAMES:
		await process_frame
	for view: String in VIEWS:
		var spec: Array = VIEWS[view]
		if spec[0] and not visual.get("drawn"):
			visual.draw(false)
		elif not spec[0] and visual.get("drawn"):
			visual.sheathe(false)
		_place(body, spec[1], spec[2], spec.size() > 3, spec[4] if spec.size() > 4 else 0.0)
		for i in SETTLE_FRAMES:
			await process_frame
		await RenderingServer.frame_post_draw
		var path := _out.path_join("%s_%s.png" % [weapon.get("id"), view])
		root.get_texture().get_image().save_png(path)
		print("saved ", path, " weapon nodes: ", visual.get_weapon_nodes().size())
	quit()


## Ground, sun and sky.
func _add_set(stage: Node3D) -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	stage.add_child(sun)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(20, 1, 20)
	shape.position.y = -0.5
	ground.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = PlaneMesh.new()
	mesh.mesh.size = Vector2(20, 20)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.42, 0.5, 0.33)
	mesh.material_override = material
	ground.add_child(mesh)
	stage.add_child(ground)
	_camera = Camera3D.new()
	_camera.fov = 45.0
	stage.add_child(_camera)
	_camera.make_current()


## Camera [param distance] metres from the void, [param yaw] degrees round
## from its front (+Z), looking at its chest.
func _place(body: Node3D, yaw: float, distance: float, on_hand := false, pitch := 0.0) -> void:
	var forward := body.global_basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length() > 0.01 else Vector3.BACK
	var offset := forward.rotated(Vector3.UP, deg_to_rad(yaw)) * distance
	var target := body.global_position + Vector3(0, 1.0, 0)
	if on_hand:
		var skeleton := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var bone := skeleton.find_bone("RightHand")
		target = (skeleton.global_transform * skeleton.get_bone_global_pose(bone)).origin
		offset = offset.rotated(offset.cross(Vector3.UP).normalized(), deg_to_rad(pitch))
		_camera.global_position = target + offset
		_camera.look_at(target)
		return
	_camera.global_position = target + offset + Vector3(0, 0.4, 0)
	_camera.look_at(target)
