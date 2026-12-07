class_name RingWall
extends StaticBody3D
## An invisible round wall: [member segments] box colliders standing on a
## circle of [member radius] around this node, so nothing walks off the edge
## of a round level. Built when it enters the tree, so the navigation bake and
## the game see the same wall.

@export_range(1.0, 500.0, 0.5, "or_greater", "suffix:m") var radius: float = 60.0
@export_range(3, 256) var segments: int = 64
@export_range(0.5, 20.0, 0.1, "suffix:m") var height: float = 3.0
@export_range(0.1, 5.0, 0.05, "suffix:m") var thickness: float = 1.0


func _ready() -> void:
	build()


func build() -> void:
	for child in get_children():
		if child is CollisionShape3D:
			remove_child(child)
			child.free()
	# Long enough that neighbouring boxes overlap at the outer edge.
	var length := TAU * (radius + thickness) / segments + 0.1
	var box := BoxShape3D.new()
	box.size = Vector3(length, height, thickness)
	for i in segments:
		var angle := TAU * i / segments
		var outward := Vector3(sin(angle), 0, cos(angle))
		var collider := CollisionShape3D.new()
		collider.name = "Segment%d" % i
		collider.shape = box
		collider.transform = Transform3D(
			Basis(Vector3.UP, angle), outward * (radius + thickness * 0.5) + Vector3.UP * height * 0.5
		)
		add_child(collider)
