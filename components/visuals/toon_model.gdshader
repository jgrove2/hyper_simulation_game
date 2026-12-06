// Banded (toon) shading for 3D character models that PixelModel captures.
// Unshaded on purpose: the light comes from light_direction (PixelModel copies
// the scene's sun into it), so the model looks the same in its private
// capture world as it would under the real sun, with hard colour bands that
// survive the pixelation.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

uniform vec4 albedo : source_color = vec4(1.0);
// Multiply albedo by the mesh's vertex colours (low-poly models painted
// with vertex colours, e.g. the wolf's fur).
uniform bool use_vertex_color = false;
// Added on top after shading (glowing eyes).
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// World-space direction the light travels in (from the sun towards the ground).
uniform vec3 light_direction = vec3(-0.35, -0.7, -0.6);
// Number of brightness bands, including the shadow band.
uniform int bands : hint_range(2, 6) = 3;
// Brightness of the darkest band and the hue it shifts towards.
uniform float shadow_brightness : hint_range(0.0, 1.0) = 0.45;
uniform vec4 shadow_tint : source_color = vec4(0.62, 0.55, 0.95, 1.0);
// Hard specular band for glossy materials (0 = off).
uniform float specular_strength : hint_range(0.0, 1.0) = 0.0;
uniform float specular_size : hint_range(0.0, 1.0) = 0.12;
// Pulls glowing surfaces this many metres towards the camera, so small
// recessed eyes are not hidden by their sockets from above (0 = off).
uniform float emission_depth_bias = 0.0;
// Glowing surfaces are multiplied by this (above 1 = past white, so the
// scene's glow blooms them). Only when drawn straight into the scene; a
// pixel capture keeps 1 and its display does the boost.
uniform float glow_boost = 1.0;
// Hit flash: rgb mixed in by alpha.
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 0.0);
// Clothing worn under a cloak: vertices whose colour alpha is below 0.5 sit
// under the cloak (tools/blender/bake_clothing_mask.py) and are not drawn
// while one is worn, so they can't poke through it.
uniform bool hide_under_cloak = false;

varying flat int under_cloak;

void vertex() {
	under_cloak = COLOR.a < 0.5 ? 1 : 0;
	// POSITION must be written on every path once the shader uses it.
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (max(emission.r, max(emission.g, emission.b)) > 0.0) {
		view.z += emission_depth_bias;
	}
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	if (hide_under_cloak && under_cloak == 1) {
		discard;
	}
	vec3 to_light = normalize((VIEW_MATRIX * vec4(-light_direction, 0.0)).xyz);
	float lambert = clamp(dot(NORMAL, to_light) * 0.5 + 0.5, 0.0, 1.0);
	float steps = float(bands - 1);
	float band = clamp(floor(lambert * float(bands)) / steps, 0.0, 1.0);
	vec3 shade = mix(vec3(shadow_brightness) * shadow_tint.rgb, vec3(1.0), band);
	vec3 base = use_vertex_color ? albedo.rgb * COLOR.rgb : albedo.rgb;
	vec3 color = base * shade;
	vec3 half_vector = normalize(to_light + VIEW);
	float highlight = step(1.0 - specular_size * 0.25, dot(NORMAL, half_vector));
	color += vec3(specular_strength * highlight);
	// Glow keeps its hue: the brighter the emission, the more the surface
	// turns into the pure (normalised) glow colour instead of clipping white.
	float glow = max(emission.r, max(emission.g, emission.b));
	if (glow > 0.0) {
		color = mix(color, emission.rgb / max(glow, 1.0), clamp(glow, 0.0, 1.0));
		color *= mix(1.0, glow_boost, clamp(glow, 0.0, 1.0));
	}
	ALBEDO = mix(color, flash_color.rgb, flash_color.a);
}
