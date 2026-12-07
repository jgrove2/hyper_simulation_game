class_name RagdollComponent
extends Node
## Lets a dead creature's body fall as physics.
##
## BONES (a [member profile] and a skeleton): [method activate] puts
## PhysicalBone3Ds on the PixelModel's shadow copy, which stands in the game
## world, and lets them go from the pose the creature died in. The PixelModel
## mirrors them onto the copy that is drawn.
## BODY (no profile or no skeleton): the whole model tumbles as one
## RigidBody3D.
##
## Either way nothing physical exists while the creature lives, and once the
## body lies still (or after max_simulation_time) the pose is kept and the
## physics nodes are freed. Corpses collide with the world only: not with
## creatures, items or each other.

signal ragdoll_started
signal ragdoll_settled

enum Mode { BONES, BODY }

## No body moving further than this (metres, radians) in SETTLE_TIME counts as
## lying still. Distance, not velocity: resting contacts keep a jittery one.
const SETTLE_DISTANCE := 0.02
const SETTLE_TURN := 0.06
const SETTLE_TIME := 0.25
## How much of a push goes up.
const LIFT := 0.25
## Push of a death with no hit behind it, in points of knockback.
const SOURCELESS_KNOCKBACK := 0.5
## BODY: kilograms, and the spin that tips the body onto its side (rad/s).
const BODY_MASS := 40.0
const TOPPLE_SPIN := 3.5
## Joints start this far (degrees) inside their limit at least.
const LIMIT_MARGIN := 5.0

@export var model: PixelModel
## The creature itself.
@export var body: CharacterBody3D
## Its capsule: the tumbling shape in BODY mode when there is no mesh to fit.
@export var collision: CollisionShape3D
## Bodies and tuning. Null = BODY mode with default tuning. Creature sets it
## from its data.
@export var profile: RagdollProfile

## How it fell (or falls). Decided by activate().
var mode: Mode = Mode.BODY

var _active: bool = false
var _settled: bool = false
var _time: float = 0.0
var _still_time: float = 0.0
## Where the bodies were when they were last seen moving.
var _still_from: Array[Transform3D] = []
var _simulator: PhysicalBoneSimulator3D
var _carry: RagdollCarryModifier
var _bones: Array[PhysicalBone3D] = []
var _rigid: RigidBody3D
var _rigid_start: Transform3D


func _ready() -> void:
	set_physics_process(false)
	if model != null:
		model.models_rebuilt.connect(reset)


func is_active() -> bool:
	return _active


## True once the body lies still (until reset).
func is_settled() -> bool:
	return _settled


## The physics bodies of the falling ragdoll (empty before and after).
func get_bodies() -> Array[PhysicsBody3D]:
	var bodies: Array[PhysicsBody3D] = []
	bodies.append_array(_bones)
	if _rigid != null:
		bodies.append(_rigid)
	return bodies


func get_profile() -> RagdollProfile:
	if profile == null:
		profile = RagdollProfile.new()
	return profile


## Push for dying to [param hit]: away from whoever dealt it and a little up,
## by its knockback, more if heavy. With no hit or no source, a small push
## in a random direction.
func impulse_from_hit(hit: HitData) -> Vector3:
	var tuning := get_profile()
	var push := Vector3.ZERO
	if hit != null and is_instance_valid(hit.source) and hit.source is Node3D and body != null:
		push = body.global_position - (hit.source as Node3D).global_position
		push.y = 0.0
	var strength := SOURCELESS_KNOCKBACK
	if push.length_squared() > 0.0001:
		push = push.normalized()
		strength = hit.knockback * (tuning.heavy_multiplier if hit.is_heavy else 1.0)
	else:
		push = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	return (push + Vector3.UP * LIFT) * strength * tuning.impulse_scale


## Lets the body fall, pushed by [param impulse] (kg m/s, world space).
func activate(impulse: Vector3) -> void:
	if _active or model == null:
		return
	reset()
	_active = true
	_time = 0.0
	_still_time = 0.0
	_still_from.clear()
	var skeleton := model.get_simulation_skeleton()
	mode = Mode.BONES if skeleton != null and _has_bones(skeleton) else Mode.BODY
	if mode == Mode.BONES:
		_start_bones(skeleton, impulse)
	else:
		_start_body(impulse)
	_ignore_creatures()
	set_physics_process(true)
	ragdoll_started.emit()


## Ends the ragdoll and gives the model back to its animation (revive).
func reset() -> void:
	_free_bodies()
	_active = false
	_settled = false
	set_physics_process(false)
	if model != null:
		model.end_ragdoll()


func _physics_process(delta: float) -> void:
	if not _active:
		return
	_time += delta
	_sync_body()
	_still_time = _still_time + delta if _is_still() else 0.0
	if _still_time >= SETTLE_TIME or _time >= get_profile().max_simulation_time:
		_settle()


## Keeps the pose the body fell into and frees the physics.
func _settle() -> void:
	if mode == Mode.BONES:
		# The bones' pose is only on the skeleton while its modifiers run;
		# the model noted it then.
		model.bake_ragdoll()
	else:
		_sync_body()
	_free_bodies()
	_active = false
	_settled = true
	set_physics_process(false)
	ragdoll_settled.emit()


func _free_bodies() -> void:
	if is_instance_valid(_simulator):
		_simulator.physical_bones_stop_simulation()
		_simulator.get_parent().remove_child(_simulator)
		_simulator.queue_free()
	_simulator = null
	if is_instance_valid(_carry):
		_carry.get_parent().remove_child(_carry)
		_carry.queue_free()
	_carry = null
	_bones.clear()
	if is_instance_valid(_rigid):
		remove_child(_rigid)
		_rigid.queue_free()
	_rigid = null


func _is_still() -> bool:
	var bodies := get_bodies()
	var asleep := true
	var still := _still_from.size() == bodies.size()
	for i in bodies.size():
		if not PhysicsServer3D.body_get_state(
			bodies[i].get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING
		):
			asleep = false
		if still:
			var from := _still_from[i]
			var now := bodies[i].global_transform
			still = (
				now.origin.distance_to(from.origin) <= SETTLE_DISTANCE
				and (
					now.basis.get_rotation_quaternion().angle_to(
						from.basis.get_rotation_quaternion()
					)
					<= SETTLE_TURN
				)
			)
	if not still and not asleep:
		_still_from.clear()
		for node in bodies:
			_still_from.append(node.global_transform)
	return still or asleep


## Corpses must not be stopped or kicked by the living, whose capsules are on
## the world layer.
func _ignore_creatures() -> void:
	for creature in get_tree().get_nodes_in_group(&"creature"):
		if creature is PhysicsBody3D:
			for node in get_bodies():
				node.add_collision_exception_with(creature)


# --- BONES --------------------------------------------------------------------


func _has_bones(skeleton: Skeleton3D) -> bool:
	if profile != null:
		for bone in profile.bones:
			if skeleton.find_bone(bone.bone_name) >= 0:
				return true
	return false


func _start_bones(skeleton: Skeleton3D, impulse: Vector3) -> void:
	_simulator = PhysicalBoneSimulator3D.new()
	_simulator.name = "Ragdoll"
	skeleton.add_child(_simulator)
	var sources: Array[RagdollBone] = []
	for source in profile.bones:
		if skeleton.find_bone(source.bone_name) >= 0:
			sources.append(source)
			_bones.append(_make_bone(source, skeleton))
	# Joint limits are measured from the pose the joint is made in, so make
	# them in the rest pose. Starting the simulation moves the bones to
	# the pose the skeleton is in.
	for i in sources.size():
		var rest := skeleton.get_bone_global_rest(skeleton.find_bone(sources[i].bone_name))
		_bones[i].global_transform = skeleton.global_transform * rest * _bones[i].body_offset
	for i in sources.size():
		_add_joint(_bones[i], sources[i], skeleton)
	_start_carrying(skeleton, sources)
	model.begin_ragdoll(skeleton.find_bone(sources[0].bone_name))
	_simulator.physical_bones_start_simulation()
	# The torso takes the push (the first two bones: hips and chest).
	var pushed := mini(2, _bones.size())
	for i in pushed:
		_bones[i].apply_central_impulse(impulse / pushed)


## Bones a body carries (RagdollBone.carries) follow it; the modifier runs
## after the simulator, so it sees where physics put the carriers.
func _start_carrying(skeleton: Skeleton3D, sources: Array[RagdollBone]) -> void:
	for source in sources:
		for carried in source.carries:
			if skeleton.find_bone(carried) < 0:
				continue
			if _carry == null:
				_carry = RagdollCarryModifier.new()
				_carry.name = "RagdollCarry"
				skeleton.add_child(_carry)
			_carry.carry(skeleton.find_bone(carried), skeleton.find_bone(source.bone_name))


func _make_bone(source: RagdollBone, skeleton: Skeleton3D) -> PhysicalBone3D:
	var bone := PhysicalBone3D.new()
	bone.name = "Ragdoll" + String(source.bone_name)
	bone.bone_name = source.bone_name
	bone.mass = source.mass
	bone.linear_damp = profile.linear_damping
	bone.angular_damp = profile.angular_damping
	bone.friction = 0.9
	bone.collision_layer = profile.collision_layer
	bone.collision_mask = RagdollProfile.RAGDOLL_MASK
	# Physics bodies are never scaled, but a bone may be (the animals'
	# imported armatures are 32x). Unscaling the body offset keeps the body at
	# scale 1 and gives the bone its scale back when the body moves it; the
	# offset itself is in metres.
	var rest := skeleton.get_bone_global_rest(skeleton.find_bone(source.bone_name))
	var scale := maxf((skeleton.global_basis * rest.basis).get_scale().x, 0.0001)
	bone.body_offset = Transform3D(Basis.from_scale(Vector3.ONE / scale), source.offset / scale)
	var shape := CollisionShape3D.new()
	shape.shape = source.make_shape()
	bone.add_child(shape)
	_simulator.add_child(bone)
	return bone


func _add_joint(bone: PhysicalBone3D, source: RagdollBone, skeleton: Skeleton3D) -> void:
	var index := skeleton.find_bone(source.bone_name)
	var rest := skeleton.get_bone_global_rest(index)
	bone.joint_offset = Transform3D(source.make_joint_basis(rest.basis), -source.offset)
	# The pose the creature died in may already be past a limit; a joint that
	# starts outside its limits throws the body across the map.
	var parent := _parent_bone(index, skeleton)
	var rest_turn := rest.basis
	var pose_turn := skeleton.get_bone_global_pose(index).basis
	if parent >= 0:
		rest_turn = skeleton.get_bone_global_rest(parent).basis.inverse() * rest_turn
		pose_turn = skeleton.get_bone_global_pose(parent).basis.inverse() * pose_turn
	var turned := (rest_turn.inverse() * pose_turn).orthonormalized()
	match source.joint:
		RagdollBone.Joint.PIN:
			bone.joint_type = PhysicalBone3D.JOINT_TYPE_PIN
		RagdollBone.Joint.CONE:
			bone.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			var swing := rad_to_deg(turned.y.angle_to(Vector3.UP))
			bone.set(&"joint_constraints/swing_span", maxf(source.swing_span, swing + LIMIT_MARGIN))
			bone.set(&"joint_constraints/twist_span", source.twist_span)
		RagdollBone.Joint.HINGE:
			bone.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
			var flex := hinge_angle(source, rest.basis, turned)
			var lower := minf(source.hinge_lower, flex - LIMIT_MARGIN)
			var upper := maxf(source.hinge_upper, flex + LIMIT_MARGIN)
			bone.set(&"joint_constraints/angular_limit_enabled", true)
			# The engine counts the angle the other way round.
			bone.set(&"joint_constraints/angular_limit_lower", -upper)
			bone.set(&"joint_constraints/angular_limit_upper", -lower)


## How far (degrees) a bone turned by [param turned] from its rest has bent
## about its hinge.
static func hinge_angle(source: RagdollBone, rest: Basis, turned: Basis) -> float:
	var frame := source.make_joint_basis(rest)
	var along := frame.inverse() * (turned * frame.x)
	return rad_to_deg(atan2(along.y, along.x))


## The nearest bone above [param index] that has a body, or -1.
func _parent_bone(index: int, skeleton: Skeleton3D) -> int:
	var parent := skeleton.get_bone_parent(index)
	while parent >= 0:
		for bone in _bones:
			if bone.get_bone_id() == parent:
				return parent
		parent = skeleton.get_bone_parent(parent)
	return -1


# --- BODY ---------------------------------------------------------------------


func _start_body(impulse: Vector3) -> void:
	_rigid = RigidBody3D.new()
	_rigid.name = "Ragdoll"
	_rigid.mass = BODY_MASS
	_rigid.linear_damp = get_profile().linear_damping
	_rigid.angular_damp = get_profile().angular_damping
	_rigid.collision_layer = get_profile().collision_layer
	_rigid.collision_mask = RagdollProfile.RAGDOLL_MASK
	var material := PhysicsMaterial.new()
	material.friction = 0.9
	_rigid.physics_material_override = material
	var shape := CollisionShape3D.new()
	_rigid.add_child(shape)
	# A box round the model lies flat on its side. With nothing to
	# see, the creature's own shape will do.
	var bounds := model.get_model_bounds()
	var lengthwise := Vector3.ZERO
	if bounds.size != Vector3.ZERO:
		var box := BoxShape3D.new()
		box.size = bounds.size
		shape.shape = box
		_rigid_start = (
			model.get_model_transform() * Transform3D(Basis.IDENTITY, bounds.get_center())
		)
		lengthwise = (
			_rigid_start.basis.z if bounds.size.z >= bounds.size.x else _rigid_start.basis.x
		)
	else:
		shape.shape = collision.shape if collision != null else SphereShape3D.new()
		_rigid_start = collision.global_transform if collision != null else body.global_transform
	add_child(_rigid)
	_rigid.global_transform = _rigid_start
	# The push carries it along and tips it over onto a side.
	var spin := lengthwise * TOPPLE_SPIN
	if Vector3.UP.cross(impulse).dot(lengthwise) < 0.0:
		spin = -spin
	_rigid.linear_velocity = impulse / BODY_MASS
	_rigid.angular_velocity = spin
	model.begin_ragdoll(-1)
	_sync_body()


## Moves the model with the tumbling body.
func _sync_body() -> void:
	if _rigid != null:
		model.set_ragdoll_motion(
			_rigid.global_transform * _rigid_start.affine_inverse(), _rigid.global_position
		)
