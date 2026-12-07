class_name HitEffectsComponent
extends Node3D
## What a blow looks like where it lands. Shared by every creature: it
## listens to the body's hurtbox and plays, at the contact point (where the
## weapon touched: HitData.contact_point, else estimated on the hurtbox),
##   flesh   a burst of blood in the species' colour (CreatureData.blood_color)
##           thrown away from the attacker, a stain on the body where it
##           landed and splats on the ground below,
##   block   sparks off the raised shield where the blade struck it,
##   parry   sparks where the blade met the guard (more and brighter when perfect),
## and shakes a nearby camera (CameraRig.add_shake) by how hard it hit.
## Every part can be switched off. No slow motion: the impact freeze is
## CombatHitStop's and the flinch CombatReceiver's.
##
## Sound is not in yet. [signal effect_played] fires for every effect, and
## each kind has an AudioStream slot that plays at the contact point when
## set, so sounds can be added without touching the code.

## An effect was played: [param kind] at [param contact] (world), with
## [param strength] 0..1. The hook for sound and anything else.
signal effect_played(kind: Kind, contact: Vector3, strength: float)

enum Kind { FLESH, BLOCK, PARRY, PERFECT_PARRY }

## Physics layer of the world geometry (ground stains are cast onto it).
const WORLD_MASK := 1
## Group of cameras that shake (CameraRig).
const SHAKE_GROUP := &"camera_shake"

@export var hurtbox: HurtboxComponent
## The creature: its data has the blood colour, its position the centre.
@export var body: Creature
## Draws the body: body stains go onto its skeleton.
@export var model: PixelModel
## Optional: block sparks start at the shield.
@export var shield_visual: ShieldVisualComponent

@export_group("Blood")
@export var blood_enabled: bool = true
## Stains on the body where it was struck.
@export var body_stains_enabled: bool = true
## Splats on the ground under the hit.
@export var ground_stains_enabled: bool = true
## Most stains on this body at once (the oldest goes).
@export var max_body_stains: int = 6
## Seconds a body stain stays (0 = for good).
@export var body_stain_lifetime: float = 20.0
## Seconds a ground stain stays (0 = for good).
@export var ground_stain_lifetime: float = 30.0
## Seconds after the hit before the ground splat appears (the blood falls).
@export var ground_stain_delay: float = 0.25
## Damage at which the blood is at full strength.
@export var full_strength_damage: float = 20.0
## How much the spray follows the blade's own motion through the body
## (0 = straight away from the attacker; 1 = an even mix).
@export_range(0.0, 2.0) var spray_follows_blade: float = 1.0

@export_group("Sparks")
@export var sparks_enabled: bool = true
## A short flash of light with the sparks.
@export var spark_light_enabled: bool = true

@export_group("Camera shake")
@export var camera_shake_enabled: bool = true
## Shake of a full-strength blow (CameraRig trauma, 0..1).
@export_range(0.0, 1.0) var camera_shake: float = 0.35

@export_group("Sound")
@export var flesh_sound: AudioStream
@export var block_sound: AudioStream
@export var parry_sound: AudioStream

## The last effect's contact point (world) and kind, for tests and tools.
var last_contact: Vector3 = Vector3.ZERO
var last_kind: Kind = Kind.FLESH

var _body_stains: Array[BloodStain] = []


func _ready() -> void:
	if hurtbox != null:
		hurtbox.hit_received.connect(_on_hit_received)
		hurtbox.hit_parried.connect(_on_hit_parried)
	if model != null:
		# Rebuilt models take their stains with them.
		model.models_rebuilt.connect(func() -> void: _body_stains.clear())


## Where on the body [param hit] lands, in world space: where the weapon
## touched it (HitData.contact_point) for a tracked blow; else on the
## surface of the hurtbox facing the attacker, at upper-torso height, and
## on the front without a source.
func get_contact_point(hit: HitData) -> Vector3:
	if hit != null and hit.has_contact:
		return hit.contact_point
	var shape := _hurtbox_shape()
	var centre := body.global_position if body != null else global_position
	var radius := 0.3
	var bottom := centre.y
	var top := centre.y + 1.5
	if shape != null:
		centre = shape.global_position
		var capsule := shape.shape as CapsuleShape3D
		var sphere := shape.shape as SphereShape3D
		var box := shape.shape as BoxShape3D
		var half_height := 0.5
		if capsule != null:
			radius = capsule.radius
			half_height = capsule.height * 0.5
		elif sphere != null:
			radius = sphere.radius
			half_height = sphere.radius
		elif box != null:
			radius = minf(box.size.x, box.size.z) * 0.5
			half_height = box.size.y * 0.5
		bottom = centre.y - half_height
		top = centre.y + half_height
	var height := lerpf(bottom, top, 0.68)
	var toward := get_hit_direction(hit) * -1.0
	return Vector3(centre.x, height, centre.z) + toward * radius


## Flat unit direction the blood is thrown: the way the weapon was moving
## through the body (HitData.contact_motion) blended with the line from
## the attacker into it. Without either: into the body's front.
func get_spray_direction(hit: HitData) -> Vector3:
	var into := get_hit_direction(hit)
	if hit == null or not hit.has_contact:
		return into
	var along := Vector3(hit.contact_motion.x, 0.0, hit.contact_motion.z)
	if along.length_squared() < 0.0001:
		return into
	var blend := into + along.normalized() * spray_follows_blade
	return blend.normalized() if blend.length_squared() > 0.0001 else into


## Flat unit direction the blow travels in (from the attacker into the
## body). Without a source: into the body's front.
func get_hit_direction(hit: HitData) -> Vector3:
	var centre := body.global_position if body != null else global_position
	var source := hit.source as Node3D if hit != null else null
	if source != null and source.is_inside_tree():
		var into := centre - source.global_position
		into.y = 0.0
		if into.length_squared() > 0.0001:
			return into.normalized()
	var facing := body.facing if body != null else null
	if facing != null:
		var ahead := Vector3(facing.aim_vector.x, 0.0, facing.aim_vector.z)
		if ahead.length_squared() > 0.0001:
			return -ahead.normalized()
	return Vector3.FORWARD


## 0..1 for [param damage] (and a heavy blow counts more).
func get_strength(hit: HitData, damage: float) -> float:
	var strength := damage / maxf(full_strength_damage, 0.001)
	if hit != null and hit.is_heavy:
		strength *= 1.4
	return clampf(strength, 0.15, 1.0)


## The stains on this body now.
func get_body_stains() -> Array[BloodStain]:
	_body_stains = BloodStain.alive(_body_stains)
	return _body_stains


## Removes every stain from the body (a revive).
func clear_body_stains() -> void:
	for stain in get_body_stains():
		stain.queue_free()
	_body_stains.clear()


func _on_hit_received(hit: HitData, damage: float) -> void:
	if hit == null:
		return
	var contact := get_contact_point(hit)
	var direction := get_hit_direction(hit)
	if hit.blocked:
		# On the shield where the blade met it; untracked: the body's middle.
		var spark_at := contact if hit.has_contact else _centre_point(contact)
		var strength := get_strength(hit, hit.amount)
		_sparks(spark_at, -direction, strength, false)
		_finish(Kind.BLOCK, spark_at, strength * 0.5, block_sound)
		return
	var strength := get_strength(hit, damage)
	if blood_enabled and _bleeds() and damage > 0.0:
		_bleed(contact, get_spray_direction(hit), strength)
	_finish(Kind.FLESH, contact, strength, flesh_sound)


func _on_hit_parried(hit: HitData) -> void:
	var direction := get_hit_direction(hit)
	var contact := get_contact_point(hit)
	if not hit.has_contact:
		contact = _centre_point(contact)
	var strength := get_strength(hit, hit.amount)
	var kind := Kind.PERFECT_PARRY if hit.perfect_parry else Kind.PARRY
	_sparks(contact, -direction, strength, hit.perfect_parry)
	_finish(kind, contact, strength * (0.6 if hit.perfect_parry else 0.4), parry_sound)


func _finish(kind: Kind, contact: Vector3, strength: float, sound: AudioStream) -> void:
	last_contact = contact
	last_kind = kind
	if camera_shake_enabled and is_inside_tree():
		get_tree().call_group(SHAKE_GROUP, &"add_shake", camera_shake * strength, contact)
	if sound != null:
		_play_sound(sound, contact)
	effect_played.emit(kind, contact, strength)


func _bleeds() -> bool:
	return body == null or body.data == null or body.data.bleeds


func _blood_color() -> Color:
	if body != null and body.data != null:
		return body.data.blood_color
	return CreatureData.new().blood_color


func _bleed(contact: Vector3, direction: Vector3, strength: float) -> void:
	var color := _blood_color()
	var burst := ImpactParticles.blood(color, direction, strength)
	_spawn_in_world(burst, contact)
	if body_stains_enabled:
		_stain_body(contact, direction, color, strength)
	if ground_stains_enabled:
		var splats := 2 if strength > 0.6 else 1
		for i in splats:
			# Thrown along the blow: further for harder hits.
			var reach := randf_range(0.15, 0.45) + strength * 0.5 * float(i)
			var side := Vector3.UP.cross(direction) * randf_range(-0.2, 0.2)
			var at := contact + direction * reach + side
			var size := lerpf(0.35, 0.75, strength) * randf_range(0.8, 1.2)
			if ground_stain_delay > 0.0 and is_inside_tree():
				get_tree().create_timer(ground_stain_delay + 0.08 * i).timeout.connect(
					_stain_ground.bind(at, color, size)
				)
			else:
				_stain_ground(at, color, size)


## A splat on the ground straight below [param at].
func _stain_ground(at: Vector3, color: Color, size: float) -> BloodStain:
	if not is_inside_tree():
		return null
	var floor_y := body.global_position.y if body != null else at.y - 1.0
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		at + Vector3.UP * 0.5, at + Vector3.DOWN * 3.0, WORLD_MASK
	)
	# Onto the world, not the bodies standing over it.
	var skipped: Array[RID] = []
	for node in get_tree().get_nodes_in_group(&"creature"):
		if node is CollisionObject3D:
			skipped.append((node as CollisionObject3D).get_rid())
	query.exclude = skipped
	var found := space.intersect_ray(query)
	if not found.is_empty():
		floor_y = (found.position as Vector3).y
	var stain := BloodStain.create(color, size, 0.6)
	stain.lifetime = ground_stain_lifetime
	stain.rotation.y = randf() * TAU
	# Only on what faces up: not up the legs of a body standing in it.
	stain.normal_fade = 0.6
	_spawn_in_world(stain, Vector3(at.x, floor_y + 0.05, at.z))
	BloodStain.track_ground(stain)
	return stain


## A stain on the drawn model where the blow landed, following the nearest
## bone so it moves with the body.
func _stain_body(contact: Vector3, direction: Vector3, color: Color, strength: float) -> BloodStain:
	if model == null:
		return null
	var copies := model.get_model_copies()
	if copies.is_empty():
		return null
	# Measured on the copy in the game world (where the contact is); put on
	# the copy that is drawn (the same pose).
	var world_copy: Node3D
	var drawn_copy: Node3D
	for pair: Array in copies:
		var for_capture: bool = pair[1]
		if not for_capture:
			world_copy = pair[0]
		if for_capture == (model.pixel_mode == PixelModel.PixelMode.FULL):
			drawn_copy = pair[0]
	if world_copy == null or drawn_copy == null:
		return null
	var world_skeleton := _skeleton_of(world_copy)
	var drawn_skeleton := _skeleton_of(drawn_copy)
	if world_skeleton == null or drawn_skeleton == null:
		return null
	var bone := _nearest_bone(world_skeleton, contact)
	if bone < 0:
		return null
	var bone_world := world_skeleton.global_transform * world_skeleton.get_bone_global_pose(bone)
	# Projects along its -Y: into the body, against the blow.
	var up := -direction
	var side := Vector3.UP.cross(up)
	if side.length_squared() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var spin := Basis(up, randf() * TAU)
	var basis := spin * Basis(side, up, side.cross(up))
	var stain_world := Transform3D(basis, contact)
	var size := lerpf(0.16, 0.3, strength)
	var stain := BloodStain.create(color, size, 0.4)
	stain.lifetime = body_stain_lifetime
	# Only the surfaces facing the blow, not the far side of a limb.
	stain.normal_fade = 0.3
	var attachment := BoneAttachment3D.new()
	attachment.name = "BloodStainAttachment"
	attachment.bone_name = drawn_skeleton.get_bone_name(bone)
	drawn_skeleton.add_child(attachment)
	attachment.add_child(stain)
	stain.transform = bone_world.affine_inverse() * stain_world
	stain.tree_exited.connect(attachment.queue_free)
	_body_stains.append(stain)
	var stains := get_body_stains()
	while stains.size() > maxi(max_body_stains, 0):
		var oldest: BloodStain = stains.pop_front()
		oldest.queue_free()
	_body_stains = stains
	return stain


func _sparks(at: Vector3, toward_attacker: Vector3, strength: float, bright: bool) -> void:
	if not sparks_enabled:
		return
	_spawn_in_world(ImpactParticles.sparks(toward_attacker, strength, bright), at)
	if spark_light_enabled:
		var light := OmniLight3D.new()
		light.name = "SparkLight"
		light.light_color = Color(1.0, 0.75, 0.4)
		light.light_energy = 1.6 if bright else 0.8
		light.omni_range = 1.6
		light.shadow_enabled = false
		_spawn_in_world(light, at)
		var tween := light.create_tween()
		tween.tween_property(light, ^"light_energy", 0.0, 0.12)
		tween.tween_callback(light.queue_free)


## The middle of the creature at the height of [param contact]: where
## block and parry sparks start.
func _centre_point(contact: Vector3) -> Vector3:
	var shape := _hurtbox_shape()
	var centre := shape.global_position if shape != null else (
		body.global_position if body != null else global_position
	)
	return Vector3(centre.x, contact.y, centre.z)


func _play_sound(stream: AudioStream, at: Vector3) -> void:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.finished.connect(player.queue_free)
	_spawn_in_world(player, at)
	player.play()


## Adds [param node] at [param at] to the world the body is in (not the
## body: effects and stains outlive a body that is freed).
func _spawn_in_world(node: Node3D, at: Vector3) -> void:
	var parent: Node = body.get_parent() if body != null and body.get_parent() != null else self
	# Placed before it enters the tree: a particle burst starts emitting in
	# its _ready, from wherever it stands then (the world origin otherwise).
	var parent_3d := parent as Node3D
	if parent_3d != null and parent_3d.is_inside_tree():
		node.position = parent_3d.global_transform.affine_inverse() * at
	else:
		node.position = at
	parent.add_child(node)
	node.global_position = at


func _hurtbox_shape() -> CollisionShape3D:
	if hurtbox == null:
		return null
	for child in hurtbox.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape != null:
			return child
	return null


static func _skeleton_of(copy: Node) -> Skeleton3D:
	var found := copy.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


static func _nearest_bone(skeleton: Skeleton3D, world_point: Vector3) -> int:
	var local := skeleton.global_transform.affine_inverse() * world_point
	var best := -1
	var best_distance := INF
	for bone in skeleton.get_bone_count():
		var distance := skeleton.get_bone_global_pose(bone).origin.distance_squared_to(local)
		if distance < best_distance:
			best_distance = distance
			best = bone
	return best
