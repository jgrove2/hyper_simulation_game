class_name ShieldVisualComponent
extends Node
## Shows the off hand's shield on every copy of a PixelModel: on the back
## while the weapon is sheathed, on the left arm while it is drawn. Plays the
## guard pose while blocking and the flinch when a hit is blocked.

@export var model: PixelModel
@export var off_hand: OffHandComponent
@export var weapon_visual: WeaponVisualComponent
## Optional: the body the shield guards. With it the raised shield gets a
## ShieldGuard that blades strike (HitboxComponent), blocking them.
@export var hurtbox: HurtboxComponent

## One per model copy.
var _rigs: Array[Rig] = []
var _serial: int = 0
var _flinch_left: float = 0.0


func _ready() -> void:
	model.models_rebuilt.connect(rebuild)
	off_hand.shield_changed.connect(func(_s: ShieldData) -> void: rebuild())
	off_hand.availability_changed.connect(func(_available: bool) -> void: _place())
	off_hand.blocking_changed.connect(_on_blocking_changed)
	off_hand.hit_blocked.connect(_on_hit_blocked)
	weapon_visual.drawn_changed.connect(func(_d: bool) -> void: _place())
	rebuild()


func _process(delta: float) -> void:
	if not off_hand.blocking:
		return
	delta *= model.local_time_scale
	if _flinch_left > 0.0:
		_flinch_left -= delta
		if _flinch_left <= 0.0:
			_hold_guard()
	elif model.get_action_serial() != _serial and _is_action_over():
		_hold_guard()  # a hit reaction had taken over


## The raised-shield collider in the game world (null without one).
func get_guard() -> ShieldGuard:
	for rig in _rigs:
		if is_instance_valid(rig.guard):
			return rig.guard
	return null


func get_shield_nodes() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for rig in _rigs:
		nodes.append(rig.shield)
	return nodes


func rebuild() -> void:
	for rig in _rigs:
		rig.free_attachments()
	_rigs.clear()
	var data := off_hand.shield
	if data == null or data.model_scene == null:
		_update_hand()
		return
	for copy in model.get_model_copies():
		var rig := _build_rig(copy[0], copy[1], data)
		if rig != null:
			_rigs.append(rig)
	_place()


## Puts [param data]'s shield on one model copy. Null when the skeleton
## lacks the bones.
func _build_rig(root: Node3D, for_capture: bool, data: ShieldData) -> Rig:
	var skeleton := BoneFrames.find_skeleton(root)
	if skeleton == null:
		return null
	var hand := skeleton.find_bone(data.hand_bone)
	var back := skeleton.find_bone(data.holster_bone)
	if hand < 0 or back < 0:
		push_warning(
			"ShieldVisualComponent: bone %s or %s not found" % [data.hand_bone, data.holster_bone]
		)
		return null
	var rig := Rig.new()
	rig.hand = BoneFrames.attach(skeleton, data.hand_bone, "ShieldHand")
	rig.holster = BoneFrames.attach(skeleton, data.holster_bone, "ShieldHolster")
	rig.hand_offset = BoneFrames.bone_offset(
		root,
		skeleton,
		hand,
		BoneFrames.hand_target(root, skeleton, hand, data.hand_position, data.hand_rotation_degrees)
	)
	rig.holster_offset = BoneFrames.bone_offset(
		root,
		skeleton,
		back,
		BoneFrames.body_target(
			root, skeleton, back, data.holster_position, data.holster_rotation_degrees
		)
	)
	rig.shield = data.model_scene.instantiate() as Node3D
	rig.shield.name = "Shield"
	rig.holster.add_child(rig.shield)
	model.dress(rig.shield, for_capture)
	if hurtbox != null and not for_capture:
		var extent := WeaponVisualComponent.mesh_extent(rig.shield)
		var padding := Vector3.ONE * data.guard_padding * 2.0
		rig.guard = ShieldGuard.create(
			extent.size + padding, extent.get_center(), hurtbox, off_hand
		)
		rig.shield.add_child(rig.guard)
	return rig


func _place() -> void:
	var held := weapon_visual.drawn and off_hand.has_usable_shield()
	for rig in _rigs:
		# A model rebuild frees the nodes before rebuild() runs.
		if not is_instance_valid(rig.shield):
			continue
		var parent: Node3D = rig.hand if held else rig.holster
		if rig.shield.get_parent() != parent:
			rig.shield.reparent(parent, false)
		rig.shield.transform = rig.hand_offset if held else rig.holster_offset
	_update_hand()


## The left hand closes on the shield's handle while it is on the arm, and
## opens again when the shield leaves it.
func _update_hand() -> void:
	var held := weapon_visual.drawn and off_hand.has_usable_shield() and not _rigs.is_empty()
	if held or model.has_shield_in_hand:
		model.has_shield_in_hand = held
		var gripping := weapon_visual.is_gripping_with_both_hands()
		model.set_fist(&"Left", held or gripping, true)


func _on_blocking_changed(blocking: bool) -> void:
	_flinch_left = 0.0
	if blocking:
		_hold_guard()
	elif _serial != 0 and model.get_action_serial() == _serial:
		model.stop_action()


func _on_hit_blocked(_hit: HitData) -> void:
	if model.has_action(off_hand.shield.block_clip):
		_serial = model.play_action(off_hand.shield.block_clip, 0.0, 1.0, false, 0.05, 0.15)
		_flinch_left = off_hand.shield.block_clip_time


func _hold_guard() -> void:
	if model.has_action(off_hand.shield.block_idle_clip):
		_serial = model.play_action(off_hand.shield.block_idle_clip, 0.0, 1.0, false, 0.12, 0.15)


func _is_action_over() -> bool:
	var clip := model.get_action_clip()
	return clip == &"" or model.get_action_time() >= model.get_action_length(clip) - 0.2


## The shield's nodes on one model copy.
class Rig:
	## Attachments that follow the hand and the holster bone.
	var hand: BoneAttachment3D
	var holster: BoneAttachment3D
	var shield: Node3D
	## The raised-shield collider (game-world copy only).
	var guard: ShieldGuard
	var hand_offset: Transform3D
	var holster_offset: Transform3D

	## Frees the attachments (and the shield on one) unless the model's own
	## rebuild already did.
	func free_attachments() -> void:
		for node: Variant in [hand, holster]:
			if is_instance_valid(node):
				var attachment := node as Node
				attachment.get_parent().remove_child(attachment)
				attachment.queue_free()
