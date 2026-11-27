class_name WeaponPickup
extends Area3D
## A weapon lying in the world. A living Human that walks into it equips it
## and the pickup disappears. Placeholder look: a small grey blade and a name
## label, until item art exists.

signal picked_up(by: Human, weapon: WeaponData)

@export var weapon: WeaponData
## Spin speed of the placeholder model, radians per second.
@export var spin_speed: float = 1.5

var _model: Node3D


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_build_look()


func _process(delta: float) -> void:
	if _model != null:
		_model.rotate_y(spin_speed * delta)


## Gives the weapon to [param human]. Returns false if it can't take it.
func give_to(human: Human) -> bool:
	if weapon == null or human == null or human.health.is_dead():
		return false
	human.weapon.equip(weapon)
	picked_up.emit(human, weapon)
	queue_free()
	return true


func _on_body_entered(body: Node3D) -> void:
	if body is Human:
		give_to(body)


func _build_look() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.75, 0.77, 0.8)
	material.metallic = 0.6
	material.roughness = 0.35
	_model = Node3D.new()
	_model.name = "Model"
	_model.position.y = 0.45
	add_child(_model)
	for part in [[Vector3(0.06, 0.7, 0.02), Vector3(0, 0.1, 0)], [Vector3(0.3, 0.05, 0.05), Vector3(0, -0.25, 0)], [Vector3(0.05, 0.18, 0.05), Vector3(0, -0.36, 0)]]:
		var box := BoxMesh.new()
		box.size = part[0]
		var mesh := MeshInstance3D.new()
		mesh.mesh = box
		mesh.material_override = material
		mesh.position = part[1]
		_model.add_child(mesh)
	var label := Label3D.new()
	label.name = "Label"
	label.text = weapon.display_name if weapon != null else "?"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.006
	label.position.y = 1.1
	label.outline_size = 6
	add_child(label)
