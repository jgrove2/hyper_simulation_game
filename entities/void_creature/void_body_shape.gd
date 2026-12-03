class_name VoidBodyShape
extends Resource
## A shape a void grows its own body into: its "hair" (TOP) or "beard"
## (FACE). Voids have no hair; they shape the top of the head or the face
## into what they feel it should look like. So a shape is a chunky,
## low-poly blob in the void skin material, hung on the head bone and
## painted with the void's skin shade.
##
## Meshes are built by tools/blender/build_void_body_shapes.py in the void model's
## own space at rest pose, so they sit on the head with no offsets.

enum Region { TOP, FACE }

@export var id: StringName
@export var display_name: String = ""
## TOP is hidden while something is worn in the HEAD equipment slot.
@export var region: Region = Region.TOP
## The mesh (a .glb whose material is named void_skin).
@export var scene: PackedScene
## Shade shift from the skin: positive is lighter, negative darker. A
## beard sits in front of the neck and chest, which are the same colour
## and have no outline between them, so face shapes are a touch lighter.
@export_range(-0.5, 0.5, 0.01) var tone: float = 0.0
## Bone the shape follows (Godot humanoid name, after retargeting).
@export var bone: StringName = &"Head"
