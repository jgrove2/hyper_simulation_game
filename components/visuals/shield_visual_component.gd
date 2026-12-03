class_name ShieldVisualComponent
extends Node
## Shows the off hand's shield on every copy of a PixelModel: on the back
## while the weapon is sheathed, on the left arm while it is drawn. Plays the
## guard pose while blocking and the flinch when a hit is blocked.

@export var model: PixelModel
@export var off_hand: OffHandComponent
@export var weapon_visual: WeaponVisualComponent

## Per model copy: {hand, holster, shield} nodes and their two offsets.
var _rigs: Array[Dictionary] = []
var _serial: int = 0
var _flinch_left: float = 0.0


func _ready() -> void:
	model.models_rebuilt.connect(rebuild)
	off_hand.shield_changed.connect(func(_s: ShieldData) -> void: rebuild())
	off_hand.blocking_changed.connect(_on_blocking_changed)
	off_hand.hit_blocked.connect(_on_hit_blocked)
	weapon_visual.drawn_changed.connect(func(_d: bool) -> void: _place())
	rebuild()


func _process(delta: float) -> void:
	if not off_hand.blocking:
		return
	if _flinch_left > 0.0:
		_flinch_left -= delta
		if _flinch_left <= 0.0:
			_hold_guard()
	elif model.get_action_serial() != _serial and _is_action_over():
		_hold_guard()  # a hit reaction had taken over


func get_shield_nodes() -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	for rig in _rigs:
		nodes.append(rig.shield)
	return nodes


func rebuild() -> void:
	for rig in _rigs:
		for key in ["hand", "holster"]:
			# Already freed when the model itself was rebuilt.
			if is_instance_valid(rig[key]):
				var node: Node = rig[key]
				node.get_parent().remove_child(node)
				node.queue_free()
	_rigs.clear()
	var data := off_hand.shield
	if data == null or data.model_scene == null:
		return
	for copy in model.get_model_copies():
		var root: Node3D = copy[0]
		var skeletons := root.find_children("*", "Skeleton3D", true, false)
		if skeletons.is_empty():
			continue
		var skeleton := skeletons[0] as Skeleton3D
		var hand := skeleton.find_bone(data.hand_bone)
		var back := skeleton.find_bone(data.holster_bone)
		if hand < 0 or back < 0:
			push_warning(
				(
					"ShieldVisualComponent: bone %s or %s not found"
					% [data.hand_bone, data.holster_bone]
				)
			)
			continue
		var rig := {}
		rig.hand = _attach(skeleton, data.hand_bone, "ShieldHand")
		rig.holster = _attach(skeleton, data.holster_bone, "ShieldHolster")
		rig.hand_offset = WeaponVisualComponent._bone_offset(
			root,
			skeleton,
			hand,
			WeaponVisualComponent.hand_target(
				root, skeleton, hand, data.hand_position, data.hand_rotation_degrees
			)
		)
		rig.holster_offset = WeaponVisualComponent._bone_offset(
			root,
			skeleton,
			back,
			WeaponVisualComponent._body_target(
				root, skeleton, back, data.holster_position, data.holster_rotation_degrees
			)
		)
		rig.shield = data.model_scene.instantiate() as Node3D
		rig.shield.name = "Shield"
		rig.holster.add_child(rig.shield)
		model.dress(rig.shield, copy[1])
		_rigs.append(rig)
	_place()


func _place() -> void:
	for rig in _rigs:
		# A model rebuild frees the nodes before rebuild() runs.
		if not is_instance_valid(rig.shield):
			continue
		var node: Node3D = rig.shield
		var parent: Node3D = rig.hand if weapon_visual.drawn else rig.holster
		if node.get_parent() != parent:
			node.reparent(parent, false)
		node.transform = rig.hand_offset if weapon_visual.drawn else rig.holster_offset


func _attach(skeleton: Skeleton3D, bone: StringName, node_name: String) -> BoneAttachment3D:
	var attachment := BoneAttachment3D.new()
	attachment.name = node_name
	attachment.bone_name = bone
	skeleton.add_child(attachment)
	return attachment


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
