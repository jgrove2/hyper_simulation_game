// ContactShadow's ground patch: black, darkest in the middle, fading to
// nothing at the edge of the plane.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

instance uniform float strength = 0.4;

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float a = pow(clamp(1.0 - d, 0.0, 1.0), 1.2);
	ALBEDO = vec3(0.0);
	ALPHA = a * strength;
}
