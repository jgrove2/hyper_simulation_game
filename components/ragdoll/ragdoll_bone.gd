class_name RagdollBone
extends Resource
## One body of a ragdoll: a capsule or box riding on a skeleton bone, and the
## joint that ties it to the nearest ragdoll bone above it. Bones without one
## of their own (hands, feet) ride on their parent.

enum Shape { CAPSULE, BOX }
enum Joint { PIN, CONE, HINGE }

@export var bone_name: StringName = &""
@export var mass: float = 1.0
## Bones outside this one's chain that move with it as they lay when it
## died: the animal rigs' IK foot roots, which carry the paws.
@export var carries: Array[StringName] = []

@export_group("Shape")
@export var shape: Shape = Shape.CAPSULE
## Sizes and offset are in metres, even on a scaled skeleton.
## Capsule: radius and full length (along the bone's Y).
@export var radius: float = 0.05
@export var length: float = 0.2
## Box: full size in the bone's own axes.
@export var size: Vector3 = Vector3(0.2, 0.2, 0.2)
## Centre of the shape in the bone's own space.
@export var offset: Vector3 = Vector3.ZERO

@export_group("Joint")
@export var joint: Joint = Joint.CONE
## Cone: how far the bone may swing from its rest pose, and twist about its
## own length, in degrees.
@export_range(0.0, 180.0) var swing_span: float = 45.0
@export_range(0.0, 180.0) var twist_span: float = 30.0
## Hinge: the axis it turns about, in the skeleton's rest space (humanoid:
## x = the character's left, y = up, z = front; the Z-up animal rigs share
## its x), and how far (degrees, 0 = rest; positive turns by the right-hand
## rule about the axis).
@export var hinge_axis: Vector3 = Vector3.RIGHT
@export_range(-180.0, 180.0) var hinge_lower: float = 0.0
@export_range(-180.0, 180.0) var hinge_upper: float = 130.0


## A new collision shape for this bone.
func make_shape() -> Shape3D:
	if shape == Shape.BOX:
		var box := BoxShape3D.new()
		box.size = size
		return box
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = maxf(length, radius * 2.0)
	return capsule


## The joint's frame in the bone's space: x along the bone (the cone's twist
## axis), z = the hinge axis. [param rest] is the bone's rest in the model.
func make_joint_basis(rest: Basis) -> Basis:
	var x := Vector3.UP
	if joint != Joint.HINGE:
		return Basis(x, Vector3.LEFT, Vector3.BACK)
	var z := (rest.orthonormalized().inverse() * hinge_axis).normalized()
	x = (x - z * x.dot(z)).normalized()
	return Basis(x, z.cross(x), z)
