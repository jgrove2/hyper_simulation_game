shader_type spatial;
// Pixel-art grass for GrassField. Each blade is a quad whose four corners
// share one root point; the vertex shader spreads them into a camera-facing
// tuft, culls it by the density map, shortens it where trampled, and sways
// the top with wind. Offsets are rounded to the sprite pixel grid so blades
// step a whole pixel at a time instead of swimming.
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D blade_atlas : source_color, filter_nearest;
uniform int atlas_variants = 4;
// r = density 0..1 in 6 steps (0, 0.2 ... 1).
uniform sampler2D density_map : filter_nearest;
// r = how trampled, 0..1.
uniform sampler2D trample_map : filter_linear;
uniform sampler2D wind_noise : repeat_enable, filter_linear;
// xy = world XZ of the map's corner, zw = 1 / map size in metres.
uniform vec4 map_rect = vec4(-20.0, -20.0, 0.025, 0.025);
// Sprite pixels per metre (1 / pixel_size of the characters).
uniform float pixels_per_metre = 16.6667;
// Tuft size in metres (width, height).
uniform vec2 blade_size = vec2(0.48, 0.6);
uniform float height_jitter = 0.35;
uniform float trample_flatten = 0.7;
uniform vec2 wind_direction = vec2(1.0, 0.3);
uniform float wind_speed = 0.06;
uniform float wind_scale = 0.05;
uniform float wind_strength = 0.12;
// 1 = undo the camera pitch squash so tufts keep their drawn proportions.
uniform float foreshortening_compensation : hint_range(0.0, 1.0) = 1.0;
uniform vec4 tint : source_color = vec4(1.0);

varying float v_variant;

vec3 snap3(vec3 v) {
	return round(v * pixels_per_metre) / pixels_per_metre;
}

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	root.xz = round(root.xz * pixels_per_metre) / pixels_per_metre;
	vec2 map_uv = (root.xz - map_rect.xy) * map_rect.zw;
	float density = texture(density_map, map_uv).r;
	float rank = COLOR.r;
	float keep = step(rank, density - 0.001) * step(0.0, map_uv.x) * step(map_uv.x, 1.0) * step(0.0, map_uv.y) * step(map_uv.y, 1.0);
	float trample = texture(trample_map, map_uv).r;

	vec3 right = INV_VIEW_MATRIX[0].xyz;
	right = normalize(vec3(right.x, 0.0, right.z));
	vec3 back = INV_VIEW_MATRIX[2].xyz;
	float pitch_cos = max(length(back.xz), 0.2);
	float stretch = mix(1.0, 1.0 / pitch_cos, foreshortening_compensation);

	float top = 1.0 - UV.y;
	float h = blade_size.y * (1.0 - height_jitter * COLOR.b) * (1.0 - trample_flatten * trample) * stretch;
	vec2 w = texture(wind_noise, root.xz * wind_scale + TIME * wind_speed * wind_direction).rg - 0.5;
	vec3 sway = vec3(w.x, 0.0, w.y) * wind_strength * top * (1.0 - trample);
	sway += vec3(right.x, 0.0, right.z) * trample * 0.12 * top * (COLOR.b - 0.5);

	vec3 offset = right * (UV.x - 0.5) * blade_size.x + vec3(0.0, h * top, 0.0) + sway;
	vec3 p = root + snap3(offset) * keep;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
	v_variant = floor(COLOR.g * float(atlas_variants));
}

void fragment() {
	vec2 uv = vec2((v_variant + UV.x) / float(atlas_variants), UV.y);
	vec4 c = texture(blade_atlas, uv) * tint;
	ALBEDO = c.rgb;
	// Light every tuft like the flat ground under it (both faces).
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
