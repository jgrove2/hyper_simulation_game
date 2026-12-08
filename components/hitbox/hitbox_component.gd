class_name HitboxComponent
extends Node3D
## The dealing end of a melee hit. Shared by every attacker.
##
## Tracked swings (the usual way): [method begin_swing] makes the weapon
## itself the hitbox until [method end_swing]. Every physics frame the
## striking part (WeaponVisualComponent.get_blade_segment; bare hands: the
## weapon's strike_bones) is swept from where it was the frame before to
## where it is now, so a blade that crosses a body between two frames still
## touches it. The sweep turns about the wielder's shoulder
## ([member pivot_height]) in sub-steps no wider than [member substep_degrees]
## instead of cutting straight across the arc, and casts rays over the swept
## surface: along the blade at every sub-step and along the paths of
## [member blade_samples] points on it. What the rays meet:
##   a HurtboxComponent   the body: a hit there,
##   a ShieldGuard        a raised shield: the hit goes to its body,
##                        blocked (HitData.struck_shield).
## A swept frame that touches both a body and its shield gives the shield.
## Each body is struck once per swing. The hit carries where it landed
## (HitData.contact_point, contact_motion) and, from that, how high
## (HurtboxComponent.get_height_at), so blood, sparks and the flinch follow
## the real blow. A parry ends the swing: nothing after it is hit.
##
## Area strikes (no weapon to track: no model, or a creature without bones):
## [method strike] finds every HurtboxComponent within a radius and a front
## arc at once, nearest first, as before.
## Hurtboxes live on physics layer 3 ("hurtboxes"), shield guards on 4.

signal hit_landed(target: HurtboxComponent, damage_dealt: float)
## A tracked swing touched [param target] (after its hurtbox took the hit;
## [member HitData.parried] says whether it was turned aside).
signal contact_made(target: HurtboxComponent, hit: HitData, damage_dealt: float)

const HURTBOX_LAYER_MASK := 1 << 2
const SHIELD_LAYER_MASK := ShieldGuard.LAYER

## Physics layers searched for hurtboxes.
@export_flags_3d_physics var hurtbox_mask: int = HURTBOX_LAYER_MASK
## Physics layers searched for raised shields.
@export_flags_3d_physics var shield_mask: int = SHIELD_LAYER_MASK
## The attacker's own hurtbox, never hit.
@export var own_hurtbox: HurtboxComponent
## When set, only hurtboxes whose parent belongs to this group can be struck.
@export var target_group: StringName
## Most targets one strike can find.
@export var max_targets: int = 16

@export_group("Weapon contact")
## Track the weapon itself. Off: every swing is an area strike (tests that
## step bodies by hand, without the animation running, use this).
@export var track_weapon: bool = true
## The main hand's weapon (its blade is swept).
@export var weapon_visual: WeaponVisualComponent
## Optional: the off hand's weapon (dual wielding).
@export var off_hand_visual: WeaponVisualComponent
## Bare hands: the weapon's strike_bones on this model.
@export var model: PixelModel
@export var weapon: WeaponComponent
## Height above this node the swing turns about (the shoulders: the
## VoidCreature hitbox sits at 0.65 m, so 1.4 m above the feet).
@export var pivot_height: float = 0.75
## Widest turn of one sub-step, degrees.
@export var substep_degrees: float = 6.0
## Furthest the tip moves in one sub-step, metres.
@export var substep_distance: float = 0.12
@export var max_substeps: int = 24
## Points along the blade whose paths are cast (2 = the ends only).
@export_range(2, 8) var blade_samples: int = 4
## Seconds a swing may stay live before it ends itself (a safety net).
@export var max_swing_time: float = 2.0

## The hit carried by the live swing (null when none).
var swing_hit: HitData = null
## Bodies the live swing has struck, in order.
var struck: Array[HurtboxComponent] = []
## Optional source of the striking segments (for previews and tests): returns
## Array[PackedVector3Array], each [from, to] in world space.
var segment_source: Callable

var _swing_time: float = 0.0
var _last: Array[PackedVector3Array] = []


## True when [param target_position] is inside the arc around [param direction]
## as seen from [param origin], ignoring height.
static func is_in_arc(
	origin: Vector3, direction: Vector3, target_position: Vector3, arc_degrees: float
) -> bool:
	var to_target := target_position - origin
	to_target.y = 0.0
	if to_target.length_squared() < 0.0001 or arc_degrees >= 360.0:
		return true
	var flat_dir := Vector3(direction.x, 0.0, direction.z)
	if flat_dir.length_squared() < 0.0001:
		return true
	var angle := rad_to_deg(flat_dir.normalized().angle_to(to_target.normalized()))
	return angle <= arc_degrees / 2.0 + 0.001


## [param from] to [param to] by [param t], turning about [param pivot]
## (the radius changes evenly): the path of a point on a swung blade.
static func arc_lerp(from: Vector3, to: Vector3, pivot: Vector3, t: float) -> Vector3:
	var a := from - pivot
	var b := to - pivot
	if a.length_squared() < 0.0001 or b.length_squared() < 0.0001:
		return from.lerp(to, t)
	if a.normalized().dot(b.normalized()) < -0.95:
		# Turning half a circle has no one way round: go straight.
		return from.lerp(to, t)
	return pivot + a.slerp(b, t)


# --- Tracked swings --------------------------------------------------------------


## Whether the weapon can be tracked now (something to sweep).
func can_track() -> bool:
	return track_weapon and is_inside_tree() and not get_segments().is_empty()


func is_swinging() -> bool:
	return swing_hit != null


## Makes the weapon live with [param hit] until [method end_swing] (or a
## parry). Returns false, doing nothing, when there is nothing to track.
func begin_swing(hit: HitData) -> bool:
	if hit == null or not can_track():
		return false
	swing_hit = hit
	struck.clear()
	_swing_time = 0.0
	_last = get_segments()
	# Already touching something (a blade starting inside a body).
	_sweep(_last, _last)
	return true


func end_swing() -> void:
	swing_hit = null
	_last.clear()


## The striking segments now, in world space: each [from, to].
func get_segments() -> Array[PackedVector3Array]:
	var segments: Array[PackedVector3Array] = []
	if segment_source.is_valid():
		segments.assign(segment_source.call())
		return segments
	var data := weapon.get_active_weapon() if weapon != null else null
	var visuals := [weapon_visual]
	if data == null or (data.use_off_hand_attacks and not data.two_handed):
		visuals.append(off_hand_visual)
	for visual in visuals:
		if visual == null:
			continue
		var blade := (visual as WeaponVisualComponent).get_blade_segment()
		if blade.size() == 2:
			segments.append(blade)
	if not segments.is_empty():
		return segments
	# Bare hands (or a weapon without a model): the striking bones.
	if data == null or data.model_scene != null or model == null:
		return segments
	var skeleton := model.get_simulation_skeleton()
	if skeleton == null or not skeleton.is_inside_tree():
		return segments
	for bone_name in data.strike_bones:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var pose := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
		var along := pose.basis.y.normalized() * data.bone_strike_length
		segments.append(PackedVector3Array([pose.origin, pose.origin + along]))
	return segments


func _physics_process(delta: float) -> void:
	advance_swing(delta)


## Samples the current blade pose. Manually driven previews call this after
## posing the weapon and disable this node's automatic physics processing.
func advance_swing(delta: float) -> void:
	if swing_hit == null:
		return
	_swing_time += delta
	if _swing_time > max_swing_time or not is_inside_tree():
		end_swing()
		return
	var now := get_segments()
	if now.size() != _last.size():
		_last = now
		_sweep(now, now)
		return
	var before := _last
	_last = now
	_sweep(before, now)


## Casts over the surface each segment swept from [param before] to
## [param now] and lands the hit on what it touched, in the order touched.
func _sweep(before: Array[PackedVector3Array], now: Array[PackedVector3Array]) -> void:
	var pivot := global_position + Vector3.UP * pivot_height
	var contacts: Array[Dictionary] = []
	var exclude: Array[RID] = []
	if own_hurtbox != null:
		exclude.append(own_hurtbox.get_rid())
	for index in now.size():
		var a0 := before[index][0]
		var t0 := before[index][1]
		var a1 := now[index][0]
		var t1 := now[index][1]
		var steps := _substeps(t0, t1, a0, a1, pivot)
		var previous := PackedVector3Array([a0, t0])
		for i in range(0, steps + 1):
			var t := float(i) / float(steps)
			var base := arc_lerp(a0, a1, pivot, t)
			var tip := arc_lerp(t0, t1, pivot, t)
			var motion := tip - previous[1] if i > 0 else t1 - t0
			# Along the blade at this sub-step.
			_cast(base, tip, float(i), motion, exclude, contacts)
			if i > 0:
				# The paths of points on the blade from the last sub-step.
				for s in blade_samples:
					var f := float(s) / float(blade_samples - 1)
					var from := previous[0].lerp(previous[1], f)
					var to := base.lerp(tip, f)
					_cast(from, to, float(i) - 0.5, to - from, exclude, contacts)
			previous = PackedVector3Array([base, tip])
	_resolve(contacts)


func _substeps(t0: Vector3, t1: Vector3, a0: Vector3, a1: Vector3, pivot: Vector3) -> int:
	var turn := 0.0
	for pair in [[t0, t1], [a0, a1]]:
		var u: Vector3 = pair[0] - pivot
		var v: Vector3 = pair[1] - pivot
		if u.length_squared() > 0.0001 and v.length_squared() > 0.0001:
			turn = maxf(turn, rad_to_deg(u.angle_to(v)))
	var travel := maxf(t0.distance_to(t1), a0.distance_to(a1))
	var steps := ceili(maxf(turn / maxf(substep_degrees, 0.1), travel / maxf(substep_distance, 0.01)))
	return clampi(steps, 1, maxi(max_substeps, 1))


## Every hurtbox or raised shield on the ray [param from]..[param to].
func _cast(
	from: Vector3,
	to: Vector3,
	order: float,
	motion: Vector3,
	exclude: Array[RID],
	contacts: Array[Dictionary]
) -> void:
	if from.distance_squared_to(to) < 0.000001:
		return
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, hurtbox_mask | shield_mask)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.hit_from_inside = true
	var skipped := exclude.duplicate()
	for _attempt in 6:
		query.exclude = skipped
		var found := space.intersect_ray(query)
		if found.is_empty():
			return
		var collider: Object = found.collider
		skipped.append(found.rid)
		var target := _owner_of(collider)
		if target == null or target == own_hurtbox or struck.has(target):
			continue
		contacts.append(
			{
				"target": target,
				"shield": collider is ShieldGuard,
				"point": found.position,
				"order": order,
				"motion": motion,
			}
		)


static func _owner_of(collider: Object) -> HurtboxComponent:
	if collider is HurtboxComponent:
		return collider
	if collider is ShieldGuard:
		return (collider as ShieldGuard).hurtbox
	return null


## One contact per body, the shield's when this frame touched it, in the
## order the blade reached them; then the hit lands on each.
func _resolve(contacts: Array[Dictionary]) -> void:
	if contacts.is_empty():
		return
	var chosen := {}
	for contact in contacts:
		var target: HurtboxComponent = contact.target
		var best: Variant = chosen.get(target)
		if best == null:
			chosen[target] = contact
		elif contact.shield and not best.shield:
			chosen[target] = contact
		elif contact.shield == best.shield and contact.order < best.order:
			chosen[target] = contact
	var ordered: Array = chosen.values()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.order < b.order)
	for contact: Dictionary in ordered:
		if swing_hit == null:
			return
		_land(contact)


func _land(contact: Dictionary) -> void:
	var target: HurtboxComponent = contact.target
	var hit := swing_hit
	struck.append(target)
	hit.has_contact = true
	hit.contact_point = contact.point
	var motion: Vector3 = contact.motion
	hit.contact_motion = motion.normalized() if motion.length_squared() > 0.000001 else Vector3.ZERO
	hit.struck_shield = contact.shield
	hit.height = target.get_height_at(hit.contact_point, hit.height)
	var dealt := target.receive_hit(hit)
	contact_made.emit(target, hit, dealt)
	if hit.parried:
		end_swing()
		return
	hit_landed.emit(target, dealt)


# --- Area strikes ------------------------------------------------------------------


## Hurtboxes whose shapes touch a sphere of [param radius] around this node
## and whose origin lies in the arc, nearest first.
func find_targets(direction: Vector3, radius: float, arc_degrees: float) -> Array[HurtboxComponent]:
	var found: Array[HurtboxComponent] = []
	if not is_inside_tree():
		return found
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = hurtbox_mask
	var origin := global_position
	for result in get_world_3d().direct_space_state.intersect_shape(query, max_targets):
		var hurtbox := result.collider as HurtboxComponent
		if hurtbox == null or hurtbox == own_hurtbox or found.has(hurtbox):
			continue
		if target_group != &"" and not hurtbox.get_parent().is_in_group(target_group):
			continue
		if is_in_arc(origin, direction, hurtbox.global_position, arc_degrees):
			found.append(hurtbox)
	found.sort_custom(
		func(a: HurtboxComponent, b: HurtboxComponent) -> bool:
			return (
				a.global_position.distance_squared_to(origin)
				< b.global_position.distance_squared_to(origin)
			)
	)
	return found


## Lands [param hit] on the targets in reach, nearest first, until one
## parries it (then [member HitData.parried] is set). Returns the hurtboxes
## the hit reached, the parrying one included. No contact point: the hit's
## has_contact is false and blocks fall back to the shield's arc.
func strike(
	hit: HitData, direction: Vector3, radius: float, arc_degrees: float
) -> Array[HurtboxComponent]:
	var targets := find_targets(direction, radius, arc_degrees)
	if hit == null:
		return targets
	hit.has_contact = false
	hit.struck_shield = false
	var reached: Array[HurtboxComponent] = []
	for target in targets:
		reached.append(target)
		var dealt := target.receive_hit(hit)
		if hit.parried:
			break
		hit_landed.emit(target, dealt)
	return reached
