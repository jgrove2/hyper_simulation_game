class_name WeaponVisualComponent
extends Node
## Shows the equipped weapon on a PixelModel: in the hand when drawn, on the
## body (with its scabbard) when sheathed.
##
## Places come from the WeaponData (hand_*, holster_*, sheathed_*) and are
## turned into bone offsets by BoneFrames.
## The weapon is added to every copy of the model (the drawn one and the
## shadow one), and again whenever the model is rebuilt.
##
## Drawing plays the weapon's draw clip and moves the weapon into the hand
## once the hand is at the hilt: from its grab time on, when the hand is
## within [constant GRAB_REACH] of the hilt or starts moving away from it
## inside [constant GRAB_NEAR],
## and at the latest [constant MAX_GRAB_WAIT] after the grab time (the layers
## over the clip, spine and hips, keep the hand from landing on the clip's
## spot, and when it gets there depends on the body). Sheathing plays the draw clip backwards, puts the weapon
## back on the body, then plays the release clip. Without clips it snaps.
## VoidCreature draws on an attack press while sheathed, without attacking.
## An attack started some other way snaps the weapon into the hand. The weapon
## then stays drawn until [method toggle] or [method sheathe], or, when set,
## [member auto_sheathe_delay] seconds after the last attack. While drawn the
## weapon arm holds the armed idle.
##
## Dual wielding: a second instance with [member is_off_hand] shows
## OffHandComponent.weapon in the off hand (WeaponData.off_hand_*: left
## grip, scabbard on the other hip, the draw clips' "_left" mirrored copies).
## The main one, given it as [member off_hand_visual], draws first and then
## has it draw; sheathing goes the other way (off hand first).

signal drawn_changed(drawn: bool)

const TwoHandedGrip := preload("res://components/visuals/two_handed_grip_modifier.gd")
## Where the left hand closes on a two-handed weapon, in hand space (see
## WeaponData.hand_position).
const SUPPORT_PALM := Vector3(0.079, 0, 0.024)

enum Stage { IDLE, DRAWING, SHEATHING, RELEASING }

## Drawing: the hand this close to the hilt takes the weapon (metres).
const GRAB_REACH := 0.1
## Drawing: within this, the hand turning away from the hilt takes it too
## (further out a turn is a stutter in the blend, not the hand going past).
const GRAB_NEAR := 0.22
## Drawing: seconds past the grab time the hand may still be on its way.
const MAX_GRAB_WAIT := 0.25

@export var model: PixelModel
@export var weapon: WeaponComponent
## Shows the off hand's weapon (OffHandComponent.weapon) instead of the main one.
@export var is_off_hand: bool = false
## Off-hand equipment and whether the main weapon leaves that hand free.
@export var off_hand: OffHandComponent
## Main instance only: the off-hand instance, drawn after this one and
## sheathed before it.
@export var off_hand_visual: WeaponVisualComponent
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

## What the draw/sheathe animation is doing.
var stage: Stage = Stage.IDLE

## One per model copy.
var _rigs: Array[Rig] = []
var _sheathe_left: float = 0.0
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
## Drawing: the closest the hand has been to the hilt so far.
var _closest_gap: float = INF
## Sheathing waits for the off-hand weapon to go back first.
var _sheathe_after_off_hand: bool = false


func _ready() -> void:
	if model != null:
		model.models_rebuilt.connect(rebuild)
	if weapon != null and not is_off_hand:
		weapon.weapon_changed.connect(func(_w: WeaponData) -> void: rebuild())
	if off_hand != null and is_off_hand:
		off_hand.weapon_changed.connect(func(_w: WeaponData) -> void: rebuild())
	if off_hand != null and not is_off_hand:
		off_hand.availability_changed.connect(_on_off_hand_availability_changed)
	if attack != null:
		attack.attack_started.connect(_on_attack_started)
		attack.attack_finished.connect(_on_attack_finished)
	if animator != null:
		animator.animation_changed.connect(_on_attack_animation)
	rebuild()


func _process(delta: float) -> void:
	# The body's own clock: in a hit-stop the grip and draw freeze with the
	# hand, so the weapon never turns or lags in a frozen fist.
	if model != null:
		delta *= model.local_time_scale
	if _sheathe_left > 0.0:
		_sheathe_left -= delta
		if _sheathe_left <= 0.0:
			sheathe()
	if (
		_sheathe_after_off_hand
		and not _off_hand_drawn()
		and off_hand_visual.stage == Stage.IDLE
	):
		_sheathe_after_off_hand = false
		sheathe()
	_update_stage(delta)
	_update_grip(delta)


## Takes the weapon in hand, playing the draw clip when [param animated].
func draw(animated: bool = true) -> void:
	_sheathe_left = 0.0
	if is_off_hand and off_hand != null and not off_hand.is_available():
		return
	var data := get_shown_weapon()
	if data == null:
		return
	var clip := _draw_clip(data)
	if animated and not drawn and model != null and model.has_action(clip):
		_reaching = true
		_closest_gap = INF
		_serial = model.play_action(clip, 0.0, 0.0, false, data.draw_reach_time)
		_set_stage(Stage.DRAWING)
	else:
		_set_stage(Stage.IDLE)
		drawn = true
		if not animated and off_hand_visual != null:
			off_hand_visual.draw(false)


## Puts the weapon back on the body, animated when [param animated].
func sheathe(animated: bool = true) -> void:
	_sheathe_left = 0.0
	if _off_hand_drawn():
		# The off hand puts its weapon away first.
		if animated:
			if off_hand_visual.stage != Stage.SHEATHING:
				off_hand_visual.sheathe()
			_sheathe_after_off_hand = true
			return
		off_hand_visual.sheathe(false)
	var data := get_shown_weapon()
	var clip := _draw_clip(data) if data != null else &""
	if animated and drawn and data != null and model != null and model.has_action(clip):
		# No fade-out when the release clip follows: a fade would pull the hand
		# off the hilt before the weapon is back on the body.
		var fade_out := 0.0 if model.has_action(_release_clip(data)) else 0.2
		_serial = model.play_action(clip, 0.0, 1.0, true, 0.12, fade_out)
		_set_stage(Stage.SHEATHING)
	else:
		_set_stage(Stage.IDLE)
		drawn = false


## Draws or sheathes. Does nothing while the hand is on its way to the
## hilt or the weapon is on its way back, so mashing can't restart the clip.
func toggle() -> void:
	if stage == Stage.SHEATHING or (stage == Stage.DRAWING and not drawn):
		return
	if _sheathe_after_off_hand or (off_hand_visual != null and off_hand_visual.stage != Stage.IDLE):
		return
	if drawn:
		sheathe()
	else:
		draw()


## True when an attack may start: nothing to draw (fists), or fully drawn.
func is_ready_to_attack() -> bool:
	if (
		off_hand_visual != null
		and off_hand_visual.get_shown_weapon() != null
		and (off_hand == null or off_hand.is_available())
	):
		if not off_hand_visual.drawn or off_hand_visual.stage != Stage.IDLE:
			return false
	return get_shown_weapon() == null or (drawn and stage == Stage.IDLE)


func is_drawing() -> bool:
	return stage == Stage.DRAWING


func is_sheathing() -> bool:
	return stage == Stage.SHEATHING or stage == Stage.RELEASING


func is_gripping_with_both_hands() -> bool:
	var data := get_shown_weapon()
	return drawn and not is_off_hand and data != null and data.two_handed


## The weapon whose model is shown: the equipped one only (fists show nothing).
func get_shown_weapon() -> WeaponData:
	if is_off_hand:
		if off_hand == null or off_hand.weapon == null or off_hand.weapon.model_scene == null:
			return null
		return off_hand.weapon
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
		rig.free_attachments()
	_rigs.clear()
	var data := get_shown_weapon()
	if data == null:
		drawn = false
		_set_stage(Stage.IDLE)
	_update_armed_idle()
	if model == null or data == null:
		return
	for copy in model.get_model_copies():
		var rig := _build_rig(copy[0], copy[1], data)
		if rig != null:
			_rigs.append(rig)
	_place()


func _set_stage(new_stage: Stage) -> void:
	var finished_drawing := stage == Stage.DRAWING and new_stage == Stage.IDLE and drawn
	stage = new_stage
	_stage_time = 0.0
	# The main weapon is out: now the off hand draws its own.
	if finished_drawing and off_hand_visual != null and not off_hand_visual.drawn:
		off_hand_visual.draw()


## The draw clip this hand plays: the off hand's mirrored copy when it has one.
func _draw_clip(data: WeaponData) -> StringName:
	return _hand_clip(data.draw_clip)


func _release_clip(data: WeaponData) -> StringName:
	return _hand_clip(data.sheathe_release_clip)


func _hand_clip(clip: StringName) -> StringName:
	if not is_off_hand or clip == &"":
		return clip
	var left := StringName(String(clip) + "_left")
	return left if model != null and model.has_action(left) else clip


func _off_hand_drawn() -> bool:
	return (
		off_hand_visual != null
		and off_hand_visual.get_shown_weapon() != null
		and (off_hand_visual.drawn or off_hand_visual.stage == Stage.DRAWING)
	)


func _on_off_hand_availability_changed(available: bool) -> void:
	if off_hand_visual == null:
		return
	if not available:
		off_hand_visual.sheathe(false)
	elif drawn and stage == Stage.IDLE:
		off_hand_visual.draw(false)
	_update_armed_idle()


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
	var length := model.get_action_length(_draw_clip(data))
	match stage:
		Stage.DRAWING:
			if _reaching:
				if _stage_time < data.draw_reach_time:
					return
				_reaching = false
				_stage_time -= data.draw_reach_time
				model.set_action_speed(1.0)
			if not drawn and _stage_time >= data.draw_grab_time and _hand_at_hilt(data):
				drawn = true
			if _stage_time >= length:
				_set_stage(Stage.IDLE)
		Stage.SHEATHING:
			if _stage_time >= length - data.draw_grab_time:
				drawn = false
				if model.has_action(_release_clip(data)):
					# Fading in here would start from the arm at the side, not the hilt.
					_serial = model.play_action(_release_clip(data), 0.0, 1.0, false, 0.0)
					_set_stage(Stage.RELEASING)
				else:
					_set_stage(Stage.IDLE)
		Stage.RELEASING:
			if _stage_time >= model.get_action_length(_release_clip(data)):
				_set_stage(Stage.IDLE)


## Whether the drawing hand should take the weapon now (see the class notes).
func _hand_at_hilt(data: WeaponData) -> bool:
	if _stage_time >= data.draw_grab_time + MAX_GRAB_WAIT:
		return true
	var gap := get_hand_to_hilt()
	if gap <= GRAB_REACH or (_closest_gap < GRAB_NEAR and gap > _closest_gap + 0.01):
		return true
	_closest_gap = minf(_closest_gap, gap)
	return false


## Distance from where the hand holds the weapon to where the sheathed
## weapon's grip is (INF without a model copy).
func get_hand_to_hilt() -> float:
	for rig in _rigs:
		if is_instance_valid(rig.hand) and is_instance_valid(rig.weapon):
			var grip := rig.hand.global_transform * rig.hand_offset.origin
			var hilt := rig.holster_point.global_transform * rig.sheathed_offset.origin
			return grip.distance_to(hilt)
	return INF


func _update_armed_idle() -> void:
	if model == null:
		return
	var data := get_shown_weapon()
	if is_off_hand:
		# The off hand only closes on its weapon; the armed idle is the main arm's.
		model.has_off_hand_weapon_in_hand = drawn and data != null
		if (off_hand == null or off_hand.is_available()) and (data != null or _gripping):
			model.set_fist(&"Left", drawn and data != null, true)
		_gripping = drawn and data != null
		return
	model.set_armed_idle(
		data.armed_idle_clip if drawn and data != null else &"",
		data != null and data.armed_locomotion,
		drawn and data != null and data.armed_idle_full_body
	)
	# The right hand closes on a drawn weapon, the left only on a two-handed
	# one. With no weapon shown and none just
	# put away, the hands are CombatAnimator's (a punch may be holding them).
	var gripping := drawn and data != null
	if data != null or _gripping:
		# A shield in the left hand is ShieldVisualComponent's.
		var left_busy := (
			model.has_shield_in_hand
			or (off_hand_visual != null and off_hand_visual.get_shown_weapon() != null)
		)
		if gripping and data.two_handed or not left_busy:
			model.set_fist(&"Left", gripping and data.two_handed, true)
		model.set_fist(&"Right", gripping, true)
	_gripping = gripping


## Puts [param data]'s weapon (and scabbard) on one model copy. Null when
## the skeleton lacks the bones.
func _build_rig(root: Node3D, for_capture: bool, data: WeaponData) -> Rig:
	var skeleton := BoneFrames.find_skeleton(root)
	if skeleton == null:
		return null
	var hand_name := data.off_hand_bone if is_off_hand else data.hand_bone
	var grip_position := data.off_hand_position if is_off_hand else data.hand_position
	var grip_rotation := data.off_hand_rotation_degrees if is_off_hand else data.hand_rotation_degrees
	var holster_position := data.off_hand_holster_position if is_off_hand else data.holster_position
	var holster_rotation := (
		data.off_hand_holster_rotation_degrees if is_off_hand else data.holster_rotation_degrees
	)
	var hand_bone := skeleton.find_bone(hand_name)
	var holster_bone := skeleton.find_bone(data.holster_bone)
	if hand_bone < 0 or holster_bone < 0:
		push_warning(
			"WeaponVisualComponent: bone %s or %s not found" % [hand_name, data.holster_bone]
		)
		return null
	var rig := Rig.new()
	var suffix := "OffHand" if is_off_hand else ""
	rig.hand = BoneFrames.attach(skeleton, hand_name, "WeaponHand" + suffix)
	rig.holster = BoneFrames.attach(skeleton, data.holster_bone, "WeaponHolster" + suffix)
	rig.hand_offset = BoneFrames.bone_offset(
		root,
		skeleton,
		hand_bone,
		BoneFrames.hand_target(root, skeleton, hand_bone, grip_position, grip_rotation)
	)
	rig.model_scale = data.get_model_scale_transform()
	if not is_off_hand:
		rig.grip_slide = Transform3D(Basis.IDENTITY, Vector3.DOWN * data.grip_offset)
	var holster_target := BoneFrames.body_target(
		root, skeleton, holster_bone, holster_position, holster_rotation
	)
	rig.holster_point = Node3D.new()
	rig.holster_point.name = "HolsterPoint"
	rig.holster.add_child(rig.holster_point)
	rig.holster_point.transform = BoneFrames.bone_offset(
		root, skeleton, holster_bone, holster_target
	)
	if data.sheath_scene != null:
		rig.sheath = data.sheath_scene.instantiate() as Node3D
		rig.sheath.name = "Sheath"
		rig.sheath.transform = rig.model_scale * rig.sheath.transform
		rig.holster_point.add_child(rig.sheath)
		model.dress(rig.sheath, for_capture)
	rig.weapon = data.model_scene.instantiate() as Node3D
	rig.weapon.name = "Weapon"
	rig.sheathed_offset = BoneFrames.euler_transform(
		data.sheathed_rotation_degrees, data.sheathed_position * data.model_scale
	) * rig.model_scale
	rig.holster_point.add_child(rig.weapon)
	model.dress(rig.weapon, for_capture)
	rig.in_world = not for_capture
	var extent := mesh_extent(rig.weapon)
	rig.blade_to = data.blade_end if data.blade_end > 0.0 else extent.end.y
	rig.blade_from = minf(data.blade_start, rig.blade_to)
	var support_hand := skeleton.find_bone(&"LeftHand")
	if not is_off_hand and data.two_handed and not is_zero_approx(data.support_grip_offset) and support_hand >= 0:
		var grip := TwoHandedGrip.new()
		grip.name = "SupportGrip"
		grip.model = model
		grip.weapon_node = rig.weapon
		grip.main_hand = hand_bone
		grip.support_grip = Transform3D(
			Basis(Vector3.UP, PI), Vector3.UP * (data.grip_offset + data.support_grip_offset)
		)
		grip.max_slide = maxf(
			data.support_grip_offset - TwoHandedGrip.MIN_HAND_GAP / data.model_scale, 0.0
		)
		var palm := BoneFrames.hand_target(root, skeleton, support_hand, SUPPORT_PALM, Vector3.ZERO)
		grip.wrist_to_grip = BoneFrames.bone_offset(root, skeleton, support_hand, palm)
		skeleton.add_child(grip)
		rig.support_grip = grip
	return rig


## The striking part of the drawn weapon in the game world: its two ends,
## [blade start, tip], in world space. Empty while sheathed or with nothing
## shown. HitboxComponent sweeps it to find what the blade touches.
func get_blade_segment() -> PackedVector3Array:
	if not drawn or stage == Stage.SHEATHING:
		return PackedVector3Array()
	for rig in _rigs:
		if rig.in_world and is_instance_valid(rig.weapon) and rig.weapon.is_inside_tree():
			var frame := rig.weapon.global_transform
			var animation := animator.current if animator != null else null
			if animation != null and animation.blade_segment.size() == 2:
				return PackedVector3Array(
					[frame * animation.blade_segment[0], frame * animation.blade_segment[1]]
				)
			return PackedVector3Array(
				[frame * Vector3(0.0, rig.blade_from, 0.0), frame * Vector3(0.0, rig.blade_to, 0.0)]
			)
	return PackedVector3Array()


## Box round the meshes under [param root], in [param root]'s own space.
static func mesh_extent(root: Node3D) -> AABB:
	var bounds := AABB()
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		meshes.append(root)
	for node in meshes:
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var to_root := Transform3D.IDENTITY
		var walker: Node = mesh
		while walker != root and walker is Node3D:
			to_root = (walker as Node3D).transform * to_root
			walker = walker.get_parent()
		var box := to_root * mesh.get_aabb()
		bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
	return bounds


func _place() -> void:
	for rig in _rigs:
		var node := rig.weapon
		var parent: Node3D = rig.hand if drawn else rig.holster_point
		if node.get_parent() != parent:
			node.reparent(parent, false)
		node.transform = _held_transform(rig) if drawn else rig.sheathed_offset
		if is_instance_valid(rig.support_grip):
			rig.support_grip.active = drawn


## The weapon in the hand: the grip turned by the attack's extra turn, the
## model slid so the hand holds it grip_offset along the shaft.
func _held_transform(rig: Rig) -> Transform3D:
	return rig.hand_offset * Transform3D(Basis(_grip)) * rig.model_scale * rig.grip_slide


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
			rig.weapon.transform = _held_transform(rig)


func _on_attack_started(_kind: WeaponComponent.AttackKind) -> void:
	if get_shown_weapon() != null:
		draw(false)


func _on_attack_finished() -> void:
	if drawn and auto_sheathe_delay > 0.0:
		_sheathe_left = auto_sheathe_delay


## The weapon's nodes on one model copy.
class Rig:
	## Attachments that follow the hand and the holster bone.
	var hand: BoneAttachment3D
	var holster: BoneAttachment3D
	## Where the scabbard hangs, under [member holster].
	var holster_point: Node3D
	var weapon: Node3D
	## Null without a scabbard.
	var sheath: Node3D
	var hand_offset: Transform3D
	var sheathed_offset: Transform3D
	var model_scale: Transform3D
	## The copy in the game world (not the pixel capture one).
	var in_world: bool = false
	## Blade from [member WeaponData.blade_start] to its tip, along the
	## weapon's +Y, in weapon space.
	var blade_from: float = 0.0
	var blade_to: float = 0.0
	var support_grip: TwoHandedGrip
	## Moves the model so the hand holds it WeaponData.grip_offset along +Y.
	var grip_slide := Transform3D.IDENTITY

	## Frees the attachments (and everything on them) unless the model's own
	## rebuild already did.
	func free_attachments() -> void:
		for node: Node in [hand, holster, support_grip]:
			if is_instance_valid(node):
				node.get_parent().remove_child(node)
				node.queue_free()
