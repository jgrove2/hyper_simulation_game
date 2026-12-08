extends Node3D

signal time_changed(seconds: float)
signal playback_changed(playing: bool)
signal hit_registered(seconds: float, damage: float)

const SupportGrip := preload("res://components/visuals/two_handed_grip_modifier.gd")
const AIM_POINT := Vector3(0, 0.9, 0.45)
const TARGET_DISTANCE := 0.85

@onready var _camera: Camera3D = $Camera3D
@onready var _spawn: Node3D = $CharacterSpawnPoint
@onready var _target: Character = $TargetNpc
@onready var _hitbox: HitboxComponent = $Hitbox
@onready var _hurtbox_shape: CollisionShape3D = _target.hurtbox_shape

var speed := 1.0
var length := 0.0
var _data: WeaponData
var _body: Node3D
var _skeleton: Skeleton3D
var _fists: FistModifier
var _player: AnimationPlayer
var _baseline: AnimationPlayer
var _hand: BoneAttachment3D
var _weapon: Node3D
var _support: SupportGrip
var _tip := 0.0
var _clip: StringName
var _attack: AttackAnimation
var _heavy := false
var _time := 0.0
var _playing := false
var _hit_this_pass := false
var _blade_debug: MeshInstance3D
var _target_debug: MeshInstance3D
var _debug_line := ImmediateMesh.new()
var _debug_material := StandardMaterial3D.new()
var _yaw := 1.12
var _pitch := 0.30
var _distance := 4.0


func _ready() -> void:
	_hitbox.segment_source = _blade_segments
	_hitbox.set_physics_process(false)
	_hitbox.hit_landed.connect(_on_hit)
	_target.health.unlimited_health = true
	# Flinch clips can carry root motion. Keep successive swings at the set range.
	if _target.root_motion != null:
		_target.root_motion.model = null
	_target.facing.face_towards(Vector3.FORWARD)
	set_target_distance(TARGET_DISTANCE)
	_debug_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_debug_material.vertex_color_use_as_albedo = true
	_blade_debug = _make_debug_mesh(self, _debug_line, _debug_material)
	var target_material := StandardMaterial3D.new()
	target_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	target_material.albedo_color = Color(0.44, 0.81, 0.91)
	_target_debug = _make_debug_mesh(_hurtbox_shape, _hurtbox_wire(), target_material)
	_update_camera()


func _hurtbox_wire() -> ImmediateMesh:
	var capsule := _hurtbox_shape.shape as CapsuleShape3D
	var radius := capsule.radius
	var half_body := capsule.height * 0.5 - radius
	var wire := ImmediateMesh.new()
	wire.surface_begin(Mesh.PRIMITIVE_LINES)
	# Rings at the seams and four meridians outline the capsule without
	# obscuring the actual target.
	for side in [-1.0, 1.0]:
		for index in 32:
			for step in [index, index + 1]:
				var angle: float = TAU * step / 32.0
				wire.surface_add_vertex(Vector3(cos(angle) * radius, side * half_body, sin(angle) * radius))
	for quarter in 4:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, PI * 0.5 * quarter)
		wire.surface_add_vertex(direction * radius + Vector3.UP * half_body)
		wire.surface_add_vertex(direction * radius - Vector3.UP * half_body)
		for side in [-1.0, 1.0]:
			for index in 8:
				for step in [index, index + 1]:
					var angle: float = PI * 0.5 * step / 8.0
					wire.surface_add_vertex(
						direction * (cos(angle) * radius)
						+ Vector3.UP * side * (half_body + sin(angle) * radius)
					)
	wire.surface_end()
	return wire


func _make_debug_mesh(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.hide()
	parent.add_child(visual)
	return visual


func show_hitboxes(enabled: bool) -> void:
	_blade_debug.visible = enabled
	_target_debug.visible = enabled
	_draw_blade()


func set_body(body: VoidData) -> void:
	_set_playing(false)
	_clip = &""
	if _body != null:
		_body.free()
	_hand = null
	_weapon = null
	_support = null
	_body = body.model_scene.instantiate() as Node3D
	_spawn.add_child(_body)
	# Some action clips carry an extracted root motion track. Keep the preview
	# planted so the target distance stays relative to the same point.
	if not _body.has_node(^"RootMotion"):
		var root_motion := Node3D.new()
		root_motion.name = "RootMotion"
		_body.add_child(root_motion)
	_skeleton = BoneFrames.find_skeleton(_body)
	_fists = null
	if _skeleton != null:
		_fists = FistModifier.new()
		_fists.active = false
		_skeleton.add_child(_fists)
	_player = _make_player()
	_player.add_animation_library(&"combat", body.combat_animations)
	_player.add_animation_library(&"movement", body.locomotion)
	_baseline = _make_player()
	_baseline.add_animation_library(&"", body.locomotion)
	_baseline.play(&"idle")
	_baseline.advance(0.0)
	set_weapon(_data)


func _make_player() -> AnimationPlayer:
	var player := AnimationPlayer.new()
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.root_node = ^".."
	player.root_motion_track = ^"RootMotion"
	_body.add_child(player)
	return player


func set_weapon(data: WeaponData) -> void:
	_hitbox.end_swing()
	if is_instance_valid(_support):
		_support.free()
	if is_instance_valid(_hand):
		_hand.free()
	_support = null
	_hand = null
	_weapon = null
	_debug_line.clear_surfaces()
	_data = data
	if data == null or data.model_scene == null or _skeleton == null:
		return
	if _skeleton.find_bone(data.hand_bone) < 0:
		return
	var instance := data.model_scene.instantiate()
	if not instance is Node3D:
		instance.free()
		return
	_hand = BoneFrames.attach(_skeleton, data.hand_bone, "WeaponHand")
	_weapon = instance
	_hand.add_child(_weapon)
	_tip = WeaponVisualComponent.mesh_extent(_weapon).end.y
	if _skeleton.find_bone(&"LeftHand") >= 0:
		_support = SupportGrip.new()
		_support.active = false
		_support.weapon_node = _weapon
		_support.main_hand = _skeleton.find_bone(data.hand_bone)
		_skeleton.add_child(_support)
	refresh_grip()


func refresh_grip() -> void:
	_hitbox.end_swing()
	if not _clip.is_empty():
		_pose(_time)


func find_clip(clip: StringName) -> StringName:
	if clip.is_empty() or _player == null:
		return &""
	var combat := StringName("combat/" + String(clip))
	if _player.has_animation(combat):
		return combat
	var movement := StringName("movement/" + String(clip))
	return movement if _player.has_animation(movement) else &""


func publication_error(data: WeaponData) -> String:
	if _weapon == null:
		return "Choose a 3D weapon model that can attach to the selected body's hand."
	if not is_finite(data.base_damage) or not is_finite(data.light_stamina_cost):
		return "Damage and stamina must be finite numbers."
	if data.base_damage < 0.0 or data.light_stamina_cost < 0.0:
		return "Damage and stamina must be zero or greater."
	if not data.hand_position.is_finite() or not data.hand_rotation_degrees.is_finite():
		return "Enter finite grip offsets."
	if data.two_handed and (not is_finite(data.support_grip_offset) or is_zero_approx(data.support_grip_offset)):
		return "Set a support hand offset for this two-handed weapon."
	if data.light_attacks.is_empty() or data.heavy_attack == null:
		return "A published weapon needs a light and a heavy attack."
	var attacks: Array[AttackAnimation] = data.light_attacks.duplicate()
	attacks.append(data.heavy_attack)
	attacks.append_array(data.dual_wield_light_attacks)
	for alternate in [data.heavy_attack_alt, data.dual_wield_heavy_attack]:
		if alternate != null:
			attacks.append(alternate)
	for attack in attacks:
		if attack == null:
			return "An attack entry is empty."
		var clip := find_clip(attack.clip)
		if clip.is_empty():
			return "Missing animation: " + String(attack.clip)
		var active_start := attack.get_active_start()
		var active_end := attack.get_active_end()
		if not is_finite(active_start) or not is_finite(active_end) or active_start < 0.0 \
				or active_start >= minf(active_end, _player.get_animation(clip).length):
			return "Invalid active window for " + String(attack.clip)
	return ""


func select_clip(clip: StringName, attack: AttackAnimation, heavy: bool) -> void:
	_clip = clip
	_attack = attack
	_heavy = heavy
	length = _player.get_animation(clip).length
	_player.play(clip)
	_player.advance(0.0)
	reset()


func reset() -> void:
	_set_playing(false)
	scrub(0.0)


func scrub(seconds: float) -> void:
	_hitbox.end_swing()
	_hit_this_pass = false
	_time = clampf(seconds, 0.0, length)
	if not _clip.is_empty():
		_pose(_time)
	time_changed.emit(_time)


func play_pause() -> void:
	if _clip.is_empty():
		return
	if not _playing and _time >= length:
		scrub(0.0)
	_set_playing(not _playing)


func _set_playing(value: bool) -> void:
	_playing = value
	playback_changed.emit(_playing)


func _physics_process(delta: float) -> void:
	if not _playing:
		return
	var next := minf(_time + delta * speed, length)
	if _attack != null and _weapon != null and not _hit_this_pass:
		_advance_contact(next)
	_time = next
	_pose(_time)
	time_changed.emit(_time)
	if _time >= length:
		_hitbox.end_swing()
		_set_playing(false)


func _advance_contact(next: float) -> void:
	var begin := maxf(_attack.get_active_start(), 0.0)
	var end := minf(_attack.get_active_end(), length)
	if next < begin or _time >= end:
		return
	var previous := _time
	if not _hitbox.is_swinging():
		_time = maxf(previous, begin)
		_pose(_time)
		var hit := HitData.new()
		hit.source = _body
		hit.amount = _data.base_damage * (_data.heavy_damage_multiplier if _heavy else 1.0)
		hit.damage_type = _data.damage_type
		hit.armor_penetration = _data.armor_penetration
		hit.is_heavy = _heavy
		hit.height = _attack.hit_height
		_hitbox.begin_swing(hit)
	var last_sample := _time
	var sample := minf(next, end)
	if sample > last_sample and not _hit_this_pass:
		_time = sample
		_pose(_time)
		_hitbox.advance_swing(sample - last_sample)
	if next >= end or _hit_this_pass:
		_hitbox.end_swing()
	_time = previous


func _pose(seconds: float) -> void:
	if _skeleton == null:
		return
	_skeleton.reset_bone_poses()
	_baseline.seek(0.0, true, true)
	_player.seek(seconds, true, true)
	if _weapon == null:
		return
	var bone := _skeleton.find_bone(_data.hand_bone)
	var target := BoneFrames.hand_target(
		_body, _skeleton, bone, _data.hand_position, _data.hand_rotation_degrees
	)
	var attack_turn := _attack.grip_rotation_degrees if _attack != null else Vector3.ZERO
	_weapon.transform = (
		BoneFrames.bone_offset(_body, _skeleton, bone, target)
		* BoneFrames.euler_transform(attack_turn, Vector3.ZERO)
		* _data.get_model_scale_transform()
		* Transform3D(Basis.IDENTITY, Vector3.DOWN * _data.grip_offset)
	)
	var grips_with_both_hands := (
		_support != null and _data.two_handed and not is_zero_approx(_data.support_grip_offset)
	)
	if grips_with_both_hands:
		var left := _skeleton.find_bone(&"LeftHand")
		var palm := BoneFrames.hand_target(
			_body, _skeleton, left, WeaponVisualComponent.SUPPORT_PALM, Vector3.ZERO
		)
		_support.wrist_to_grip = BoneFrames.bone_offset(_body, _skeleton, left, palm)
		_support.support_grip = Transform3D(
			Basis(Vector3.UP, PI), Vector3.UP * (_data.grip_offset + _data.support_grip_offset)
		)
		_support.max_slide = maxf(
			_data.support_grip_offset - SupportGrip.MIN_HAND_GAP / _data.model_scale, 0.0
		)
		_support.apply_grip()
	var left_holds_weapon := _data.hand_bone == &"LeftHand"
	_fists.amounts[&"Left"] = 1.0
	_fists.amounts[&"Right"] = 1.0
	_fists.gripping[&"Left"] = left_holds_weapon or grips_with_both_hands
	_fists.gripping[&"Right"] = not left_holds_weapon
	_fists.apply_fists()
	_hand.on_skeleton_update()
	_draw_blade()


func _blade_segments() -> Array[PackedVector3Array]:
	if _weapon == null:
		return []
	var local := _attack.blade_segment if _attack != null else PackedVector3Array()
	if local.size() != 2:
		var tip := _data.blade_end if _data.blade_end > 0.0 else _tip
		local = PackedVector3Array([
			Vector3.UP * minf(_data.blade_start, tip), Vector3.UP * tip
		])
	return [PackedVector3Array([_weapon.to_global(local[0]), _weapon.to_global(local[1])])]


func _draw_blade() -> void:
	if not _blade_debug.visible:
		return
	_debug_line.clear_surfaces()
	var segments := _blade_segments()
	if segments.is_empty():
		return
	var active := (
		_attack != null and _time >= _attack.get_active_start() and _time <= _attack.get_active_end()
	)
	_debug_line.surface_begin(Mesh.PRIMITIVE_LINES)
	_debug_line.surface_set_color(Color(0.46, 1.0, 0.55) if active else Color(1.0, 0.79, 0.32))
	for point in segments[0]:
		_debug_line.surface_add_vertex(to_local(point))
	_debug_line.surface_end()


func _on_hit(hurtbox: HurtboxComponent, damage: float) -> void:
	if hurtbox != _target.hurtbox:
		return
	_hit_this_pass = true
	hit_registered.emit(_time, damage)


func set_target_distance(meters: float) -> void:
	_hitbox.end_swing()
	_target.position = Vector3(0.0, _target.position.y, meters)


func orbit(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_yaw -= event.relative.x * 0.008
		_pitch = clampf(_pitch + event.relative.y * 0.008, -0.1, 1.35)
		_update_camera()
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				_distance = maxf(1.1, _distance * 0.9)
			MOUSE_BUTTON_WHEEL_DOWN:
				_distance = minf(10.0, _distance / 0.9)
			_:
				return
		_update_camera()


func _update_camera() -> void:
	var flat := cos(_pitch) * _distance
	_camera.position = AIM_POINT + Vector3(sin(_yaw) * flat, sin(_pitch) * _distance, cos(_yaw) * flat)
	_camera.look_at(AIM_POINT)
