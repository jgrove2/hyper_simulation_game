class_name HitboxComponent
extends Node3D
## The dealing end of a melee hit. Shared by every attacker.
##
## On [method strike] it finds every HurtboxComponent within a radius and a
## front arc (one swing can hit several targets), skips the attacker's own
## hurtbox, and hands each one the HitData, nearest first. A target that
## parries stops the swing: the ones behind it are not hit. It queries the physics space
## directly at the moment of the strike, so there is no lingering Area3D.
## Hurtboxes live on physics layer 3 ("hurtboxes").

signal hit_landed(target: HurtboxComponent, damage_dealt: float)

const HURTBOX_LAYER_MASK := 1 << 2

## Physics layers searched for hurtboxes.
@export_flags_3d_physics var hurtbox_mask: int = HURTBOX_LAYER_MASK
## The attacker's own hurtbox, never hit.
@export var own_hurtbox: HurtboxComponent
## When set, only hurtboxes whose parent belongs to this group can be struck.
@export var target_group: StringName
## Most targets one strike can find.
@export var max_targets: int = 16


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
## the hit reached, the parrying one included.
func strike(
	hit: HitData, direction: Vector3, radius: float, arc_degrees: float
) -> Array[HurtboxComponent]:
	var targets := find_targets(direction, radius, arc_degrees)
	if hit == null:
		return targets
	var reached: Array[HurtboxComponent] = []
	for target in targets:
		reached.append(target)
		var dealt := target.receive_hit(hit)
		if hit.parried:
			break
		hit_landed.emit(target, dealt)
	return reached
