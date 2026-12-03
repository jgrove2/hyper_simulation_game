class_name StunIndicator
extends Node3D
## Placeholder stun marker: a ring of little stars spinning above the head
## while [member stun] lasts. Built in code, no art needed.

@export var stun: StunComponent
## Height of the ring above the body's origin (metres).
@export var height: float = 1.75
@export var radius: float = 0.22
## Turns per second.
@export var spin_speed: float = 1.2
@export var color: Color = Color(1.0, 0.9, 0.35)
@export_range(1, 12) var star_count: int = 5

var _ring: Node3D


func _ready() -> void:
	_build()
	visible = false
	if stun != null:
		stun.stun_started.connect(func(_d: float) -> void: visible = true)
		stun.stun_ended.connect(func() -> void: visible = false)


func _process(delta: float) -> void:
	if visible:
		_ring.rotate_y(TAU * spin_speed * delta)


func _build() -> void:
	position.y = height
	_ring = Node3D.new()
	_ring.name = "Ring"
	add_child(_ring)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.015
	torus.outer_radius = radius
	torus.rings = 24
	torus.ring_segments = 6
	var band := MeshInstance3D.new()
	band.mesh = torus
	band.material_override = material
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.add_child(band)
	var star := SphereMesh.new()
	star.radius = 0.04
	star.height = 0.08
	star.radial_segments = 6
	star.rings = 3
	for i in star_count:
		var dot := MeshInstance3D.new()
		dot.mesh = star
		dot.material_override = material
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := TAU * i / star_count
		dot.position = Vector3(cos(angle), 0.0, sin(angle)) * radius
		_ring.add_child(dot)
