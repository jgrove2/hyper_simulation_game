class_name ImpactParticles
extends CPUParticles3D
## One-shot burst of particles at a hit: blood droplets on flesh, sparks on a
## shield or a parried blade. Plays once at its position and frees itself.
## CPU particles: cheap for a few dozen, the same on every renderer, and they
## run in headless tests.

enum Kind { BLOOD, SPARKS }

static var _meshes: Dictionary = {}


## Blood droplets of [param color] thrown along [param direction] (world,
## any length) at [param strength] (0..1: count, speed and size grow).
static func blood(color: Color, direction: Vector3, strength: float) -> ImpactParticles:
	var burst := ImpactParticles.new()
	burst.name = "BloodBurst"
	strength = clampf(strength, 0.0, 1.0)
	burst.amount = int(lerpf(14.0, 40.0, strength))
	burst.lifetime = 0.7
	burst.explosiveness = 0.95
	burst.mesh = _mesh(Kind.BLOOD)
	burst.direction = _launch(direction, 0.35)
	burst.spread = 32.0
	burst.initial_velocity_min = lerpf(1.2, 2.0, strength)
	burst.initial_velocity_max = lerpf(2.6, 4.5, strength)
	burst.gravity = Vector3(0.0, -11.0, 0.0)
	burst.damping_min = 0.5
	burst.damping_max = 1.5
	burst.scale_amount_min = lerpf(0.6, 0.9, strength)
	burst.scale_amount_max = lerpf(1.2, 1.8, strength)
	burst.scale_amount_curve = _shrink_curve(0.55)
	burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	burst.emission_sphere_radius = 0.05
	var lighter := color.lightened(0.15)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 1.0])
	ramp.colors = PackedColorArray([lighter, color.darkened(0.25)])
	burst.color_ramp = ramp
	return burst


## Sparks off metal or wood, thrown back along [param direction] (towards
## the attacker). [param strength] 0..1; [param bright] for a perfect parry.
static func sparks(direction: Vector3, strength: float, bright: bool = false) -> ImpactParticles:
	var burst := ImpactParticles.new()
	burst.name = "Sparks"
	strength = clampf(strength, 0.0, 1.0)
	burst.amount = int(lerpf(16.0, 36.0, strength)) * (2 if bright else 1)
	burst.lifetime = 0.35
	burst.explosiveness = 1.0
	burst.mesh = _mesh(Kind.SPARKS)
	burst.particle_flag_align_y = true
	burst.direction = _launch(direction, 0.45)
	burst.spread = 55.0
	burst.initial_velocity_min = lerpf(3.0, 4.5, strength)
	burst.initial_velocity_max = lerpf(6.0, 9.0, strength)
	burst.gravity = Vector3(0.0, -9.8, 0.0)
	burst.damping_min = 2.0
	burst.damping_max = 4.0
	burst.scale_amount_min = 0.7
	burst.scale_amount_max = 1.3
	burst.scale_amount_curve = _shrink_curve(0.3)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	# HDR: above 1 the scene's glow blooms them.
	ramp.colors = PackedColorArray([
		Color(4.0, 3.6, 2.6) if bright else Color(3.2, 2.4, 1.1),
		Color(2.4, 1.1, 0.25),
		Color(0.7, 0.15, 0.02),
	])
	burst.color_ramp = ramp
	return burst


## Unit launch direction: [param direction] flattened and tipped up by
## [param lift] (sprays go up and out, never into the ground).
static func _launch(direction: Vector3, lift: float) -> Vector3:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		return Vector3.UP
	return (flat.normalized() + Vector3.UP * lift).normalized()


static func _shrink_curve(hold: float) -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(hold, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	return curve


static func _mesh(kind: Kind) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.disable_receive_shadows = true
	var mesh: PrimitiveMesh
	if kind == Kind.SPARKS:
		# A thin streak, stood along its velocity (particle_flag_align_y).
		var box := BoxMesh.new()
		box.size = Vector3(0.012, 0.11, 0.012)
		mesh = box
	else:
		var drop := SphereMesh.new()
		drop.radius = 0.022
		drop.height = 0.044
		drop.radial_segments = 6
		drop.rings = 3
		mesh = drop
	mesh.material = material
	_meshes[kind] = mesh
	return mesh


func _ready() -> void:
	one_shot = true
	emitting = true
	finished.connect(queue_free)
