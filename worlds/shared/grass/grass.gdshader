shader_type spatial;
render_mode cull_disabled, world_vertex_coords, specular_disabled;

uniform sampler2D trample_map : filter_linear, repeat_disable;
uniform sampler2D wind_noise : repeat_enable, filter_linear;
uniform float detail_distance = 20.0;
uniform vec4 base_color : source_color = vec4(0.19, 0.30, 0.12, 1.0);
uniform vec4 tip_color : source_color = vec4(0.41, 0.56, 0.22, 1.0);
uniform vec4 gust_color : source_color = vec4(0.53, 0.66, 0.27, 1.0);

varying flat float tip_highlight;
varying flat float patch_tint;
varying vec3 grass_normal;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 offset = VERTEX - root;
	float distance_to_camera = distance(root, CAMERA_POSITION_WORLD);
	float density = 1.0 - smoothstep(detail_distance * 0.43, max(detail_distance, 0.001), distance_to_camera);
	if (detail_distance <= 0.0 || INSTANCE_CUSTOM.z < density) {
		float trample = texture(trample_map, INSTANCE_CUSTOM.xy).r;
		vec2 direction = vec2(0.94, -0.34);
		vec2 across = vec2(-direction.y, direction.x);
		vec2 axes = vec2(dot(root.xz, direction), dot(root.xz, across));
		vec2 wind_uv = axes * vec2(0.24, 0.12) - vec2(TIME * 0.26, 0.0);
		float gust = smoothstep(0.20, 0.78, texture(wind_noise, wind_uv).r);
		float flutter = sin(TIME * 5.0 + dot(root.xz, vec2(2.1, 3.6))) * 0.020;
		float bend = ((gust - 0.22) * 0.25 + flutter) * UV.y * UV.y;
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
