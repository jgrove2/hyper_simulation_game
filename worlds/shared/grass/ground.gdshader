shader_type spatial;

uniform int surface_type = 0; // Meadow, road, stone, bare dirt.
varying vec2 ground_position;

float hash(vec2 p) {
	vec3 cell = fract(p.xyx * 0.1031);
	cell += dot(cell, cell.yzx + 33.33);
	return fract((cell.x + cell.y) * cell.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	ground_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = ground_position;
	float variation = noise(p * 0.7) * 0.60 + noise(p * 4.0) * 0.27 + noise(p * 22.0) * 0.13;
	vec3 low = vec3(0.073, 0.130, 0.028);
	vec3 high = vec3(0.190, 0.262, 0.063);
	if (surface_type == 1) {
		low = vec3(0.173, 0.121, 0.066);
		high = vec3(0.335, 0.249, 0.147);
	} else if (surface_type == 2) {
		low = vec3(0.125, 0.136, 0.131);
		high = vec3(0.287, 0.303, 0.274);
		variation = mix(variation, floor(noise(p * 2.3) * 6.0) / 5.0, 0.30);
	} else if (surface_type == 3) {
		low = vec3(0.114, 0.071, 0.039);
		high = vec3(0.227, 0.154, 0.086);
	}
	ALBEDO = mix(low, high, variation);
	ROUGHNESS = 1.0;
	SPECULAR = 0.18;
}
