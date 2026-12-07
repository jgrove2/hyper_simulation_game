shader_type spatial;
render_mode cull_disabled, world_vertex_coords, specular_disabled;

uniform sampler2D trample_map : filter_linear, repeat_disable;
uniform sampler2D wind_noise : repeat_enable, filter_linear;
uniform float draw_distance = 48.0;
uniform float detail_distance = 24.0;
uniform float far_density = 0.5;
uniform float edge_fade = 0.2;
uniform float wind_wavelength = 9.0;
uniform float wind_speed = 1.1;
uniform float wind_strength = 0.24;
uniform vec2 wind_direction = vec2(0.94, -0.34);
uniform vec4 base_color : source_color = vec4(0.19, 0.30, 0.12, 1.0);
uniform vec4 tip_color : source_color = vec4(0.41, 0.56, 0.22, 1.0);
uniform vec4 gust_color : source_color = vec4(0.53, 0.66, 0.27, 1.0);

const float MAX_SPREAD = 1.7;

varying flat float tip_highlight;
varying flat float patch_tint;
varying vec3 grass_normal;

// Matches GrassField.density_at_distance(): full near, far_density beyond
// detail_distance, then a fade to nothing at the edge of draw_distance.
float density_at(float d) {
	if (draw_distance <= 0.0) {
		return 1.0;
	}
	float detail = min(detail_distance, draw_distance);
	float near = 1.0 - (1.0 - far_density) * smoothstep(detail * 0.4, detail, d);
	float fade_start = draw_distance * (1.0 - edge_fade);
	return near * (1.0 - smoothstep(fade_start, draw_distance, d));
}

float patch_phase(vec2 p) {
	return sin(dot(p, vec2(0.13, 0.21))) * 1.6;
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 offset = VERTEX - root;
	float distance_to_camera = distance(root, CAMERA_POSITION_WORLD);
	float density = density_at(distance_to_camera);
	float rank = INSTANCE_CUSTOM.z;
	if (rank < density) {
		// Thinned tufts spread wider so the far field still covers the ground.
		offset.xz *= clamp(inversesqrt(max(density, 0.01)), 1.0, MAX_SPREAD);
		float trample = texture(trample_map, INSTANCE_CUSTOM.xy).r;
		vec2 direction = wind_direction;
		vec2 across = vec2(-direction.y, direction.x);
		vec2 axes = vec2(dot(root.xz, direction), dot(root.xz, across));
		// A gust front is broader across the wind than along it.
		vec2 wind_uv = (axes - vec2(TIME * wind_speed, 0.0)) / (wind_wavelength * vec2(3.0, 4.5));
		float gust = smoothstep(0.22, 0.78, texture(wind_noise, wind_uv).r);
		// A slow sway under the gusts, out of phase across the field.
		float sway = sin(TIME * 0.9 - axes.x * 0.35 + patch_phase(root.xz)) * 0.18;
		float bend = ((gust - 0.25) + sway * 0.3) * wind_strength * UV.y * UV.y;
		offset.xz += direction * mix(bend, UV.y * 0.11, trample);
		offset.y *= 1.0 - 0.70 * trample;
		VERTEX = root + offset;
		tip_highlight = gust * (1.0 - trample);
	} else {
		VERTEX = root;
		tip_highlight = 0.0;
	}
	grass_normal = mix(vec3(0.0, 1.0, 0.0), NORMAL, 0.52);
	patch_tint = INSTANCE_CUSTOM.w;
}

void fragment() {
	// A blade has the same upward-biased normal on both sides.
	NORMAL = normalize(mat3(VIEW_MATRIX) * grass_normal);
	vec3 tips = mix(tip_color.rgb, gust_color.rgb, tip_highlight * 0.57);
	ALBEDO = mix(base_color.rgb, tips, smoothstep(0.0, 1.0, UV.y));
	ALBEDO *= mix(0.84, 1.14, patch_tint);
	ROUGHNESS = 1.0;
}
