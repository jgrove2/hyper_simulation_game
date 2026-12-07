class_name HitRecoilModifier
extends SkeletonModifier3D
## The jolt of a blow, on top of whatever the clips play: the spine bends
## along the line the blow travels, the head whips after it and the
## shoulders turn away from the struck side, then springs bring it all back.
## Because it follows the blow's own line (not one of four clips), a hit from
## the front-left rocks the body back and to the right, and it shows over a
## swing or a stagger as well as over a flinch. Where the blow lands shapes
## it: a high one snaps the head, a mid one rocks the chest, a low one folds
## the body over the gut while the hips give.
##
## PixelModel calls [method kick] on a hit and [method advance] each frame on
## the body's own clock (a hit-stop holds the jolt until the freeze ends).
## Angles are radians in the model's space (front = +Z, as glTF), as in
## BodyMotionModifier: + pitch tips the top forward, + roll tips it to the
## body's right, + yaw turns it to the body's left.

## A damped spring for one channel (x = pitch, y = roll, or yaw in x alone).
class Spring:
	var value: Vector2 = Vector2.ZERO
	var velocity: Vector2 = Vector2.ZERO
	var omega: float
	var zeta: float

	func _init(new_omega: float, new_zeta: float) -> void:
		omega = new_omega
		zeta = new_zeta

	## Adds the speed that carries a spring at rest out to [param peak].
	func kick(peak: Vector2) -> void:
		velocity += peak * HitRecoilModifier.launch_speed(omega, zeta)

	func step(delta: float) -> void:
		var accel := -value * omega * omega - velocity * 2.0 * zeta * omega
		velocity += accel * delta
		value += velocity * delta

	func is_resting() -> bool:
		return value.length_squared() < 1e-8 and velocity.length_squared() < 1e-6

	func reset() -> void:
		value = Vector2.ZERO
		velocity = Vector2.ZERO


## Peak angles (degrees) at full strength, per HitData.Height:
## [spine bend along the blow, head along the blow, hips along the blow,
## shoulders' turn away from the struck side].
const SHAPES := {
	HitData.Height.MID: [16.0, 10.0, 3.0, 9.0],
	HitData.Height.HIGH: [8.0, 30.0, 0.0, 12.0],
	# Low: the spine folds the other way (over the blow) while the hips give.
	HitData.Height.LOW: [-14.0, -8.0, 9.0, 6.0],
}
const SPINE_BONES: Array[StringName] = [&"Spine", &"Chest", &"UpperChest"]
const SPINE_SHARES: Array[float] = [0.3, 0.35, 0.35]
const HEAD_BONES: Array[StringName] = [&"Neck", &"Head"]
const HEAD_SHARES: Array[float] = [0.4, 0.6]
## Longest integration step: finer steps keep the springs on their peaks.
const MAX_STEP := 1.0 / 240.0

## Scales every angle (0 turns the recoil off).
var amount: float = 1.0

var _spine := Spring.new(12.0, 0.5)
var _head := Spring.new(17.0, 0.35)
var _hips := Spring.new(14.0, 0.6)
var _twist := Spring.new(12.0, 0.5)


## Speed (per unit of peak) that carries a spring of [param omega] and
## damping ratio [param zeta], at rest, out to a peak of 1.
static func launch_speed(omega: float, zeta: float) -> float:
	if zeta >= 1.0:
		return omega * exp(1.0)
	var root := sqrt(1.0 - zeta * zeta)
	return omega / exp(-zeta / root * atan(root / zeta))


## Bend (pitch, roll) that tips the top of the body along [param push]
## (model space, flat, unit) by [param angle].
static func bend_along(push: Vector3, angle: float) -> Vector2:
	return Vector2(push.z, -push.x) * angle


## A blow traveling along [param push] (model space; its height is ignored)
## that lands at [param height], [param strength] 0..1.
func kick(push: Vector3, height: HitData.Height, strength: float) -> void:
	var flat := Vector3(push.x, 0.0, push.z)
	if flat.length_squared() < 0.0001 or strength <= 0.0:
		return
	flat = flat.normalized()
	var shape: Array = SHAPES.get(height, SHAPES[HitData.Height.MID])
	var scale := deg_to_rad(1.0) * strength
	_spine.kick(bend_along(flat, shape[0] * scale))
	_head.kick(bend_along(flat, shape[1] * scale))
	_hips.kick(bend_along(flat, shape[2] * scale))
	# Pushed towards its left (+X) means struck on the right: the right
	# shoulder goes back, a turn to the right (- yaw).
	_twist.kick(Vector2(-flat.x * shape[3] * scale, 0.0))


## Runs the springs for [param delta] seconds of the body's time.
func advance(delta: float) -> void:
	while delta > 0.0:
		var step := minf(delta, MAX_STEP)
		for spring: Spring in [_spine, _head, _hips, _twist]:
			spring.step(step)
		delta -= step


## Drops the jolt at once (a revive).
func reset() -> void:
	for spring: Spring in [_spine, _head, _hips, _twist]:
		spring.reset()


func is_resting() -> bool:
	return _spine.is_resting() and _head.is_resting() and _hips.is_resting() and _twist.is_resting()


## Spine bend now (pitch, roll), radians.
func get_spine_bend() -> Vector2:
	return _spine.value * amount


## Head bend now (pitch, roll), radians.
func get_head_bend() -> Vector2:
	return _head.value * amount


## Shoulders' turn now (yaw), radians.
func get_twist() -> float:
	return _twist.value.x * amount


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null or amount <= 0.0 or is_resting():
		return
	var hips := _hips.value * amount
	_bend(skeleton, &"Hips", hips)
	var spine := get_spine_bend()
	var twist := get_twist()
	for i in SPINE_BONES.size():
		_bend(skeleton, SPINE_BONES[i], spine * SPINE_SHARES[i])
		BodyMotionModifier._rotate(skeleton, SPINE_BONES[i], Vector3.UP, twist * SPINE_SHARES[i])
	var head := get_head_bend()
	for i in HEAD_BONES.size():
		_bend(skeleton, HEAD_BONES[i], head * HEAD_SHARES[i])


static func _bend(skeleton: Skeleton3D, bone: StringName, bend: Vector2) -> void:
	BodyMotionModifier._rotate(skeleton, bone, Vector3.RIGHT, bend.x)
	BodyMotionModifier._rotate(skeleton, bone, Vector3.BACK, bend.y)
