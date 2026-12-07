class_name HurtboxComponent
extends Area3D
## The receiving end of every hit. Shared by player and enemies.
##
## In order: a parry (ParryComponent) turns the hit aside completely: no
## damage, stun or knockback. Then armor. Then a raised shield
## (OffHandComponent) takes its share of the damage; a blocked hit causes no
## stun, and its knockback shrinks by the shield's damage_reduction. The final
## damage goes to HealthComponent, and stuns and knockback are announced for
## movement and animation to react to.

## A hit is about to be applied (before damage, so before any death it causes).
signal hit_incoming(hit: HitData)
signal hit_received(hit: HitData, damage_dealt: float)
## A hit was parried (the hit carries perfect_parry). Nothing was applied.
signal hit_parried(hit: HitData)
signal stunned(duration: float)
signal knocked_back(strength: float, source: Node)

@export var health: HealthComponent
## Optional: a parry turns hits from the front aside.
@export var parry: ParryComponent
## Optional: a raised shield takes damage out of hits from the front.
@export var off_hand: OffHandComponent
## Flat armor. Placeholder until equipment provides it.
@export var armor: float = 0.0
## Where on the body a contact counts as high or low, as a share of the
## hurtbox shape's height from its bottom (see [method get_height_at]).
@export_range(0.0, 1.0) var high_from: float = 0.8
@export_range(0.0, 1.0) var low_below: float = 0.42


## How high on the body the world point [param point] is: HIGH above
## [member high_from] of the shape's height (head, neck, shoulders), LOW
## under [member low_below] (hips, legs), MID between. [param fallback]
## without a shape to measure.
func get_height_at(point: Vector3, fallback: HitData.Height = HitData.Height.MID) -> HitData.Height:
	var span := get_vertical_span()
	if span.y - span.x < 0.01:
		return fallback
	var share := (point.y - span.x) / (span.y - span.x)
	if share >= high_from:
		return HitData.Height.HIGH
	if share < low_below:
		return HitData.Height.LOW
	return HitData.Height.MID


## Bottom and top (world y) of the first collision shape.
func get_vertical_span() -> Vector2:
	for child in get_children():
		var shape := child as CollisionShape3D
		if shape == null or shape.shape == null or not shape.is_inside_tree():
			continue
		var centre := shape.global_position.y
		var half := 0.0
		if shape.shape is CapsuleShape3D:
			half = (shape.shape as CapsuleShape3D).height * 0.5
		elif shape.shape is SphereShape3D:
			half = (shape.shape as SphereShape3D).radius
		elif shape.shape is BoxShape3D:
			half = (shape.shape as BoxShape3D).size.y * 0.5
		elif shape.shape is CylinderShape3D:
			half = (shape.shape as CylinderShape3D).height * 0.5
		return Vector2(centre - half, centre + half)
	return Vector2.ZERO


## Applies [param hit] to the owner. Returns the health damage dealt.
## One HitData can travel to several targets (HitboxComponent), so the
## per-target flag [member HitData.blocked] is reset here first.
func receive_hit(hit: HitData) -> float:
	if hit == null or (health != null and health.is_dead()):
		return 0.0
	hit.blocked = false
	if parry != null and parry.try_deflect(hit):
		hit_parried.emit(hit)
		return 0.0
	hit_incoming.emit(hit)
	var damage := DamageCalculator.resolve(hit, armor)
	var knockback := hit.knockback
	if off_hand != null:
		damage = off_hand.absorb(hit, damage)
		if hit.blocked:
			knockback *= 1.0 - off_hand.get_damage_reduction()
	var dealt := health.take_damage(damage) if health != null else 0.0
	if knockback > 0.0:
		knocked_back.emit(knockback, hit.source)
	if hit.causes_stun() and not hit.blocked:
		stunned.emit(hit.stun_duration)
	hit_received.emit(hit, dealt)
	return dealt
