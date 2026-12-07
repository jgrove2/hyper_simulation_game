class_name GrassSurface
extends Resource
## A flat, grass-free ground patch. The same polygon draws the surface and excludes tufts.

enum Surface { ROAD, STONE, DIRT }

## Boundary in the GrassField's local XZ coordinates, in metres.
@export var outline: PackedVector2Array
@export var surface: Surface = Surface.DIRT
