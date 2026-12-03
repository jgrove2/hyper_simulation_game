class_name StunVignette
extends CanvasLayer
## A faint red vignette over the screen while the player is stunned.
## Built in code: one full-screen ColorRect with a small shader.

@export var stun: StunComponent
@export var color: Color = Color(0.75, 0.05, 0.05, 0.45)
## Seconds the vignette takes to fade in or out.
@export var fade_time: float = 0.12

const SHADER := """
shader_type canvas_item;
uniform vec4 tint : source_color;
uniform float strength = 0.0;
void fragment() {
	vec2 d = UV - vec2(0.5);
	float edge = smoothstep(0.25, 0.75, length(d) * 1.4);
	COLOR = vec4(tint.rgb, tint.a * edge * strength);
}
"""

var _rect: ColorRect
var _material: ShaderMaterial
var _strength: float = 0.0


func _ready() -> void:
	layer = 5
	_rect = ColorRect.new()
	_rect.name = "Vignette"
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter(&"tint", color)
	_rect.material = _material
	add_child(_rect)
	_apply()


func _process(delta: float) -> void:
	var target := 1.0 if stun != null and stun.is_stunned() else 0.0
	if _strength == target:
		return
	_strength = move_toward(_strength, target, delta / maxf(fade_time, 0.001))
	_apply()


## How strong the vignette is now (0 = gone, 1 = full).
func get_strength() -> float:
	return _strength


func _apply() -> void:
	_material.set_shader_parameter(&"strength", _strength)
	_rect.visible = _strength > 0.0
