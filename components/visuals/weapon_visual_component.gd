class_name WeaponVisualComponent
extends Node
## Shows the equipped weapon on a PixelModel: in the hand when drawn, on the
## body (with its scabbard) when sheathed.
##
## Places come from the WeaponData (hand_*, holster_*, sheathed_*). They are
## given in the character's own terms (along the hand, the character's front,
## its left) and turned into bone-local offsets from the skeleton's rest pose,
## so they hold for any humanoid imported through the shared bone map.
## The weapon is added to every copy of the model (the drawn one and the
## shadow one), and again whenever the model is rebuilt.
##
## Drawing plays the weapon's draw clip and moves the weapon into the hand at
## its grab time; sheathing plays the draw clip backwards, puts the weapon
## back on the body, then plays the release clip. Without clips it snaps.
## VoidCreature draws on an attack press while sheathed, without attacking.
## An attack started some other way snaps the weapon into the hand. The weapon
## then stays drawn until [method toggle] or [method sheathe], or, when set,
## [member auto_sheathe_delay] seconds after the last attack. While drawn the
## weapon arm holds the armed idle.

signal drawn_changed(drawn: bool)

@export var model: PixelModel
@export var weapon: WeaponComponent
## Optional: draws on attack_started and sheathes after the delay.
@export var attack: MeleeAttackComponent
## Optional: its attack clips turn the weapon in the hand (grip_rotation_degrees).
@export var animator: CombatAnimator
## Seconds that turn takes.
@export var grip_time: float = 0.08
## Seconds after an attack before the weapon goes back on the body (0 = never).
@export var auto_sheathe_delay: float = 0.0

var drawn: bool = false:
	set(value):
		if value == drawn:
			return
		drawn = value
		_place()
		_update_armed_idle()
		drawn_changed.emit(drawn)

## Per model copy: {hand, holster, weapon, sheath} nodes.
var _rigs: Array[Dictionary] = []
var _sheathe_left: float = 0.0

enum Stage { IDLE, DRAWING, SHEATHING, RELEASING }
## What the draw/sheathe animation is doing.
var stage: Stage = Stage.IDLE
var _stage_time: float = 0.0
## Drawing: the hand is still on its way to the hilt.
var _reaching: bool = false
## The hands were closed on a drawn weapon.
var _gripping: bool = false
var _grip := Quaternion.IDENTITY
var _grip_from := Quaternion.IDENTITY
var _grip_to := Quaternion.IDENTITY
var _grip_progress: float = 1.0
var _serial: int = 0


func _ready() -> void:
	if model != null:
		model.models_rebuilt.connect(rebuild)
	if weapon != null:
		weapon.weapon_changed.connect(func(_w: WeaponData) -> void: rebuild())
	if attack != null:
		attack.attack_started.connect(_on_attack_started)
		attack.attack_finished.connect(_on_attack_finished)
	if animator != null:
		animator.animation_changed.connect(_on_attack_animation)
	rebuild()


func _process(delta: float) -> void:
	if _sheathe_left > 0.0:
		_sheathe_left -= delta
		if _sheathe_left <= 0.0:
			sheathe()
	_update_stage(delta)
	_update_grip(delta)


## Takes the weapon in hand, playing the draw clip when [param animated].
func draw(animated: bool = true) -> void:
	_sheathe_left = 0.0
	var data := get_shown_weapon()
	if data == null:
		return
	if animated and not drawn and model != null and model.has_action(data.draw_clip):
		_reaching = true
		_serial = model.play_action(data.draw_clip, 0.0, 0.0, false, data.draw_reach_time)
		_set_stage(Stage.DRAWING)
	else:
		_set_stage(Stage.IDLE)
		drawn = true


## Puts the weapon back on the body, animated when [param animated].
func sheathe(animated: bool = true) -> void:
	_sheathe_left = 0.0
	var data := get_shown_weapon()
	if animated and drawn and data != null and model != null and model.has_action(data.draw_clip):
		# No fade-out when the release clip follows: a fade would pull the hand
		# off the hilt before the weapon is back on the body.
		var fade_out := 0.0 if model.has_action(data.sheathe_release_clip) else 0.2
		_serial = model.play_action(data.draw_clip, 0.0, 1.0, true, 0.12, fade_out)
		_set_stage(Stage.SHEATHING)
	else:
		_set_stage(Stage.IDLE)
		drawn = false


## Draws or sheathes. Does nothing while the hand is on its way to the
## hilt or the weapon is on its way back, so mashing can't restart the clip.
func toggle() -> void:
	if stage == Stage.SHEATHING or (stage == Stage.DRAWING and not drawn):
		return
	if drawn:
		sheathe()
	else:
		draw()


## True when an attack may start: nothing to draw (fists), or fully drawn.
func is_ready_to_attack() -> bool:
	return get_shown_weapon() == null or (drawn and stage == Stage.IDLE)


func is_drawing() -> bool:
	return stage == Stage.DRAWING


func is_sheathing() -> bool:
	return stage == Stage.SHEATHING or stage == Stage.RELEASING


func _set_stage(new_stage: Stage) -> void:
	stage = new_stage
	_stage_time = 0.0


func _update_stage(delta: float) -> void:
	if stage == Stage.IDLE:
		return
	var data := get_shown_weapon()
	# Another clip (an attack) took over, or the weapon went away: settle.
	if data == null or model == null or model.get_action_serial() != _serial:
		if stage == Stage.DRAWING:
			drawn = true
		elif stage == Stage.SHEATHING:
			drawn = false
		_set_stage(Stage.IDLE)
		return
	_stage_time += delta
	var length := model.get_action_length(data.draw_clip)
	match stage:
		Stage.DRAWING:
			if _reaching:
				if _stage_time < data.draw_reach_time:
					return
				_reaching = false
				_stage_time -= data.draw_reach_time
				model.set_action_speed(1.0)
			if _stage_time >= data.draw_grab_time:
				drawn = true
			if _stage_time >= length:
				_set_stage(Stage.IDLE)
		Stage.SHEATHING:
			if _stage_time >= length - data.draw_grab_time:
				drawn = false
				if model.has_action(data.sheathe_release_clip):
					# Fading in here would start from the arm at the side, not the hilt.
					_serial = model.play_action(data.sheathe_release_clip, 0.0, 1.0, false, 0.0)
					_set_stage(Stage.RELEASING)
				else:
					_set_stage(Stage.IDLE)
		Stage.RELEASING:
			if _stage_time >= model.get_action_length(data.sheathe_release_clip):
				_set_stage(Stage.IDLE)


func _update_armed_idle() -> void:
	if model == null:
		return
	var data := get_shown_weapon()
	model.set_armed_idle(data.armed_idle_clip if drawn and data != null else &"")
	# The right hand closes on a drawn weapon, the left only on a two-handed
	# one. With no weapon shown and none just
	# put away, the hands are CombatAnimator's (a punch may be holding them).
	var gripping := drawn and data != null
	if data != null or _gripping:
		model.set_fist(&"Left", gripping and data.two_handed)
		model.set_fist(&"Right", gripping)
	_gripping = gripping


## The weapon whose model is shown: the equipped one only (fists show nothing).
func get_shown_weapon() -> WeaponData:
	if weapon == null or weapon.weapon == null or weapon.weapon.model_scene == null:
		return null
	return weapon.weapon


## The weapon node in each model copy (empty when nothing is shown).
func get_weapon_nodes() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for rig in _rigs:
		nodes.append(rig.weapon)
	return nodes


func get_sheath_nodes() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for rig in _rigs:
		if rig.sheath != null:
			nodes.append(rig.sheath)
	return nodes


## Removes the shown weapon from every copy and adds the current one again.
func rebuild() -> void:
	for rig in _rigs:
		for key in ["hand", "holster"]:
			# Already freed when the model itself was rebuilt.
			if is_instance_valid(rig[key]):
				var node: Node = rig[key]
				node.get_parent().remove_child(node)
				node.queue_free()
	_rigs.clear()
	var data := get_shown_weapon()
	if data == null:
		drawn = false
		_set_stage(Stage.IDLE)
	_update_armed_idle()
	if model == null or data == null:
		return
	for copy in model.get_model_copies():
		var root: Node3D = copy[0]
		var skeletons := root.find_children("*", "Skeleton3D", true, false)
		if skeletons.is_empty():
			continue
		var skeleton := skeletons[0] as Skeleton3D
		var hand_bone := skeleton.find_bone(data.hand_bone)
		var holster_bone := skeleton.find_bone(data.holster_bone)
		if hand_bone < 0 or holster_bone < 0:
			push_warning(
				(
					"WeaponVisualComponent: bone %s or %s not found"
					% [data.hand_bone, data.holster_bone]
				)
			)
			continue
		var rig := {}
		rig.hand = _attach(skeleton, data.hand_bone, "WeaponHand")
		rig.holster = _attach(skeleton, data.holster_bone, "WeaponHolster")
		rig.hand_offset = _bone_offset(
			root, skeleton, hand_bone, _hand_target(root, skeleton, hand_bone, data)
		)
		var holster_target := _body_target(
			root, skeleton, holster_bone, data.holster_position, data.holster_rotation_degrees
		)
		var holster_point := Node3D.new()
		holster_point.name = "HolsterPoint"
		rig.holster.add_child(holster_point)
		holster_point.transform = _bone_offset(root, skeleton, holster_bone, holster_target)
		rig.holster_point = holster_point
		rig.sheath = null
		if data.sheath_scene != null:
			rig.sheath = data.sheath_scene.instantiate() as Node3D
			rig.sheath.name = "Sheath"
			holster_point.add_child(rig.sheath)
			model.dress(rig.sheath, copy[1])
		rig.weapon = data.model_scene.instantiate() as Node3D
		rig.weapon.name = "Weapon"
		rig.sheathed_offset = Transform3D(
			Basis.from_euler(data.sheathed_rotation_degrees * (PI / 180.0)), data.sheathed_position
		)
		holster_point.add_child(rig.weapon)
		model.dress(rig.weapon, copy[1])
		_rigs.append(rig)
	_place()


func _place() -> void:
	for rig in _rigs:
		var node: Node3D = rig.weapon
		var parent: Node3D = rig.hand if drawn else rig.holster_point
		if node.get_parent() != parent:
			node.reparent(parent, false)
		node.transform = (
			rig.hand_offset * Transform3D(Basis(_grip)) if drawn else rig.sheathed_offset
		)


func _on_attack_animation(animation: AttackAnimation) -> void:
	var degrees := animation.grip_rotation_degrees if animation != null else Vector3.ZERO
	_grip_from = _grip
	_grip_to = Quaternion.from_euler(degrees * (PI / 180.0))
	_grip_progress = 0.0


func _update_grip(delta: float) -> void:
	if _grip_progress >= 1.0:
		return
	_grip_progress = minf(_grip_progress + delta / maxf(grip_time, 0.001), 1.0)
	_grip = _grip_from.slerp(_grip_to, _grip_progress)
	for rig in _rigs:
		if drawn and is_instance_valid(rig.weapon):
			rig.weapon.transform = rig.hand_offset * Transform3D(Basis(_grip))


func _attach(skeleton: Skeleton3D, bone: StringName, node_name: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = node_name
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	return attachment


## Rest transform of [param bone] in the model copy's space.
static func _bone_rest_in_model(root: Node3D, skeleton: Skeleton3D, bone: int) -> Transform3D:
	return _skeleton_in_model(root, skeleton) * skeleton.get_bone_global_rest(bone)


static func _skeleton_in_model(root: Node3D, skeleton: Skeleton3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var node: Node = skeleton
	while node != null and node != root:
		if node is Node3D:
			t = (node as Node3D).transform * t
		node = node.get_parent()
	return t


## Turns a target in model space into the offset under the bone's attachment.
## (A BoneAttachment3D sits at the bone's pose in skeleton space.)
static func _bone_offset(
	root: Node3D, skeleton: Skeleton3D, bone: int, target: Transform3D
) -> Transform3D:
	var skel := _skeleton_in_model(root, skeleton)
	var rest := skeleton.get_bone_global_rest(bone)
	return rest.affine_inverse() * skel.affine_inverse() * target


## Hand frame (T-pose rest): x along the hand, y the character's front (+Z of the model),
## z = x cross y, at the hand bone; then the weapon's offset in it.
static func _hand_target(
	root: Node3D, skeleton: Skeleton3D, bone: int, data: WeaponData
) -> Transform3D:
	return hand_target(root, skeleton, bone, data.hand_position, data.hand_rotation_degrees)


static func hand_target(
	root: Node3D, skeleton: Skeleton3D, bone: int, position: Vector3, rotation_degrees: Vector3
) -> Transform3D:
	var rest := _bone_rest_in_model(root, skeleton, bone)
	# Along the arm into the hand (forearm -> hand), which in the T-pose is
	# also along the hand; the bone's own axes depend on the import.
	var along := rest.basis.y.normalized()
	var parent := skeleton.get_bone_parent(bone)
	if parent >= 0:
		var from_parent := rest.origin - _bone_rest_in_model(root, skeleton, parent).origin
		if from_parent.length() > 0.001:
			along = from_parent.normalized()
	var front := (Vector3.BACK - along * along.dot(Vector3.BACK)).normalized()
	var frame := Transform3D(Basis(along, front, along.cross(front)), rest.origin)
	var offset := Transform3D(Basis.from_euler(rotation_degrees * (PI / 180.0)), position)
	return frame * offset


## Body frame: the model's own axes (x left, y up, z front) at the bone.
static func _body_target(
	root: Node3D, skeleton: Skeleton3D, bone: int, position: Vector3, rotation_degrees: Vector3
) -> Transform3D:
	var rest := _bone_rest_in_model(root, skeleton, bone)
	return Transform3D(Basis.from_euler(rotation_degrees * (PI / 180.0)), rest.origin + position)


func _on_attack_started(_kind: WeaponComponent.AttackKind) -> void:
	if get_shown_weapon() != null:
		draw(false)


func _on_attack_finished() -> void:
	if drawn and auto_sheathe_delay > 0.0:
		_sheathe_left = auto_sheathe_delay
