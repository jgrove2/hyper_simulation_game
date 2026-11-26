class_name FacingIndicator
extends Node3D
## Ground ring around the character with a nub pointing along the facing
## aim vector. Builds its own meshes so the scene stays simple.

@export var facing: FacingComponent
@export var radius: float = 0.55
@export var color: Color = Color(1.0, 1.0, 1.0, 0.55)
## Height above the ground, avoids z-fighting.
@export var height: float = 0.03

var _ring: MeshInstance3D
var _nub: MeshInstance3D


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.no_depth_test = false

	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.03
	torus.outer_radius = radius
	torus.rings = 48
	torus.ring_segments = 4
	_ring = MeshInstance3D.new()
	_ring.name = "Ring"
	_ring.mesh = torus
	_ring.material_override = material
	_ring.position.y = height
	_ring.scale = Vector3(1.0, 0.1, 1.0)
	add_child(_ring)

	var prism := PrismMesh.new()
	prism.size = Vector3(0.16, 0.14, 0.02)
	_nub = MeshInstance3D.new()
	_nub.name = "Nub"
	_nub.mesh = prism
	_nub.material_override = material
	add_child(_nub)
	_place_nub()


func _process(_delta: float) -> void:
	_place_nub()


## Nub position relative to the indicator, for tests.
func get_nub_position() -> Vector3:
	return _nub.position


func _place_nub() -> void:
	if _nub == null:
		return
	var aim := facing.aim_vector if facing != null else Vector3.BACK
	_nub.position = aim * (radius + 0.08) + Vector3(0.0, height, 0.0)
	# Lay the prism flat with its tip pointing along aim.
	_nub.basis = Basis(Vector3.UP, FacingComponent.yaw_of(aim)) * Basis(Vector3.RIGHT, -PI / 2.0)
