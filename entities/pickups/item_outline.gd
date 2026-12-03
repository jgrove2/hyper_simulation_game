class_name ItemOutline
extends MeshInstance3D
## The glow line around a focused ItemPickup: a ring of whole texels around
## the item's pixel picture, outside its dark outline. It draws on the same
## quad and capture as the item. It ignores depth, so grass and the ground
## don't eat parts of the line.

const SHADER := preload("res://entities/pickups/item_outline.gdshader")

@export var color: Color = Color(1.0, 0.86, 0.35)
## Thinnest the line gets, in screen pixels. It is drawn in whole texels, so it
## is at least one texel wide and gets more when zoomed out.
@export var width: float = 2.0


## Rings the item shown by [param display] (the quad ItemCapture made).
func build(display: MeshInstance3D) -> void:
	name = "Outline"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh = display.mesh
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.render_priority = 2
	material.set_shader_parameter(&"line_color", color)
	material.set_shader_parameter(&"line_width", width)
	material.set_shader_parameter(&"image",
		(display.material_override as ShaderMaterial).get_shader_parameter(&"image"))
	material_override = material
	display.add_child(self)
