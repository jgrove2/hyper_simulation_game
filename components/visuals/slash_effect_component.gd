class_name SlashEffectComponent
extends Node3D
## Draws a weapon swing flat on the ground, over the area the hitbox tests.
##
## Sits at the wielder's feet, raised by the data's height. Listens to a
## MeleeAttackComponent and reads the active weapon's SlashEffectData (none =
## draws nothing). On attack_started it turns to the locked aim and fits a
## ring sector from the data's inner radius to the weapon's hit_radius over
## hit_arc_degrees. The
## sweep runs right to left and crosses the aim line on the strike frame;
## then it fades. Heavy swings can show a telegraph outline during the
## wind-up. On the strike it can flatten the grass inside the hit area.
## A heavy's telegraph fills with its charge and stays full while held at
## max; the heavy sweep starts on release and widens with the charge.
## Draws only: hits are decided by HitboxComponent.

const SHADER := preload("res://components/visuals/slash_effect.gdshader")

@export var attack: MeleeAttackComponent
@export var weapon: WeaponComponent
@export var facing: FacingComponent
## Mesh segments across the arc.
@export var segments: int = 24
## Keep equal to the sprites' pixel size.
@export var pixel_size: float = 0.06
## GrassField nodes are found through this group.
@export var grass_group: StringName = &"grass_field"

var sweep: MeshInstance3D
var telegraph: MeshInstance3D
var slash: SlashEffectData
var heavy: bool = false
## Seconds since the attack started.
var elapsed: float = 0.0
## Seconds from the start to the strike (real time).
var windup: float = 0.0
var sweep_start: float = INF
var has_struck: bool = false
var active: bool = false

var _mesh_cache: Dictionary[Vector3, ArrayMesh] = {}


func _ready() -> void:
	sweep = _make_layer("Sweep", 0)
	telegraph = _make_layer("Telegraph", 1)
	hide_effect()
	if attack != null:
		attack.attack_started.connect(_on_attack_started)
		attack.strike_in.connect(_on_strike_in)
		attack.struck.connect(_on_struck)
		attack.attack_finished.connect(hide_effect)


func _process(delta: float) -> void:
	if active:
		advance(delta)


## Sweep progress 0..1 (0 = edge at the right side, 1 = at the left side).
func get_sweep_progress() -> float:
	if slash == null or elapsed < sweep_start:
		return 0.0
	return clampf((elapsed - sweep_start) / maxf(slash.get_sweep_time(heavy), 0.001), 0.0, 1.0)


func get_fade() -> float:
	if slash == null:
		return 0.0
	var sweep_end := sweep_start + slash.get_sweep_time(heavy)
	if elapsed <= sweep_end:
		return 1.0
	return clampf(1.0 - (elapsed - sweep_end) / maxf(slash.fade_time, 0.001), 0.0, 1.0)


## Telegraph fill 0..1: the heavy's charge (or time through the wind-up).
func get_telegraph_progress() -> float:
	if attack != null and heavy:
		return attack.charge
	return clampf(elapsed / maxf(windup, 0.001), 0.0, 1.0)


func advance(delta: float) -> void:
	elapsed += delta
	_set_param(telegraph, &"progress", get_telegraph_progress())
	var progress := get_sweep_progress()
	sweep.visible = elapsed >= sweep_start
	_set_param(sweep, &"progress", progress)
	var fade := get_fade()
	_set_param(sweep, &"fade", fade)
	if progress >= 1.0 and fade <= 0.0:
		hide_effect()


func hide_effect() -> void:
	active = false
	if sweep != null:
		sweep.visible = false
		telegraph.visible = false


## Flat ring sector in XZ, forward = -Z, from [param inner] to [param outer]
## metres over [param arc_degrees]. Cached per shape.
func get_sector_mesh(inner: float, outer: float, arc_degrees: float) -> ArrayMesh:
	var key := Vector3(inner, outer, arc_degrees)
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var half := deg_to_rad(minf(arc_degrees, 360.0)) / 2.0
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in segments + 1:
		var angle := -half + 2.0 * half * i / segments
		var dir := Vector3.FORWARD.rotated(Vector3.UP, angle)
		vertices.append(dir * inner)
		vertices.append(dir * outer)
		if i < segments:
			var a := i * 2
			indices.append_array([a, a + 1, a + 3, a, a + 3, a + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh_cache[key] = mesh
	return mesh


func _on_attack_started(kind: WeaponComponent.AttackKind) -> void:
	var data := weapon.get_active_weapon() if weapon != null else null
	slash = data.slash_effect if data != null else null
	if slash == null:
		hide_effect()
		return
	heavy = kind == WeaponComponent.AttackKind.HEAVY
	elapsed = 0.0
	windup = 0.0
	# Unknown until strike_in (light) or the strike itself (heavy release).
	sweep_start = INF
	has_struck = false
	active = true
	var aim := facing.aim_vector if facing != null else Vector3.FORWARD
	rotation = Vector3(0.0, FacingComponent.yaw_of(aim), 0.0)
	position.y = slash.height
	var mesh := get_sector_mesh(slash.inner_radius, data.hit_radius, data.hit_arc_degrees)
	for layer: MeshInstance3D in [sweep, telegraph]:
		layer.mesh = mesh
		_set_param(layer, &"inner_radius", slash.inner_radius)
		_set_param(layer, &"outer_radius", data.hit_radius)
		_set_param(layer, &"half_arc", deg_to_rad(minf(data.hit_arc_degrees, 360.0)) / 2.0)
		_set_param(layer, &"pixel_size", pixel_size)
		_set_param(layer, &"progress", 0.0)
		_set_param(layer, &"fade", 1.0)
	_set_param(sweep, &"color", slash.get_color(heavy))
	_set_param(sweep, &"band_width", slash.get_band_width(heavy))
	_set_param(sweep, &"trail", slash.trail)
	_set_param(telegraph, &"color", slash.telegraph_color)
	sweep.visible = false
	telegraph.visible = heavy and slash.heavy_telegraph


func _on_strike_in(seconds: float) -> void:
	if not active:
		return
	windup = seconds
	# The edge crosses the aim line (half way) on the strike frame. Counted
	# from now: a heavy only sends it once let go, after its charge.
	sweep_start = elapsed + maxf(seconds - slash.get_sweep_time(heavy) / 2.0, 0.0)
	sweep.visible = elapsed >= sweep_start


func _on_struck(_kind: WeaponComponent.AttackKind, _targets: Array[HurtboxComponent]) -> void:
	if not active:
		return
	has_struck = true
	telegraph.visible = false
	if heavy and attack != null:
		_set_param(sweep, &"band_width", slash.get_band_width(true, attack.charge))
	# Strikes can land early (exhaustion changes, zero wind-ups): never show
	# less than half the sweep on the strike frame.
	var half_done := elapsed - slash.get_sweep_time(heavy) / 2.0
	sweep_start = minf(sweep_start, half_done)
	advance(0.0)
	if slash.flatten_grass:
		_flatten_grass()


func _flatten_grass() -> void:
	if not is_inside_tree():
		return
	var data := weapon.get_active_weapon()
	var aim := -global_basis.z
	for grass in get_tree().get_nodes_in_group(grass_group):
		if grass.has_method(&"stamp_trample_sector"):
			grass.stamp_trample_sector(global_position, aim, data.hit_radius, data.hit_arc_degrees)


func _make_layer(layer_name: String, mode: int) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"mode", mode)
	material.render_priority = 1 + mode
	var layer := MeshInstance3D.new()
	layer.name = layer_name
	layer.material_override = material
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(layer)
	return layer


func _set_param(layer: MeshInstance3D, param: StringName, value: Variant) -> void:
	(layer.material_override as ShaderMaterial).set_shader_parameter(param, value)
