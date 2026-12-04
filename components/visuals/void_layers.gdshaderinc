// The inside of a void's body: a slow, very dark violet mist (three drifting
// noise layers) and sparse twinkling specks, all in screen pixels so they
// stay put on screen while the body moves over them, like a hole into
// another place. Shared by void_skin.gdshader (model drawn straight into the
// scene) and pixel_display.gdshader (model drawn as pixel art).

float void_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float void_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(void_hash(i), void_hash(i + vec2(1.0, 0.0)), u.x),
		mix(void_hash(i + vec2(0.0, 1.0)), void_hash(i + vec2(1.0, 1.0)), u.x),
		u.y);
}

// [param px]: screen position in pixels. [param speck_radius]: speck size in
// pixels (at least a pixel-art texel, so specks survive the pixelation).
vec3 void_layers(vec2 px, float t, float mist, float stars, float speed, float speck_radius) {
	float s = t * speed;
	vec2 p = px / 110.0;
	float m = void_noise(p + vec2(s * 0.05, s * 0.02)) * 0.5;
	m += void_noise(p * 2.3 + vec2(-s * 0.07, s * 0.03)) * 0.3;
	m += void_noise(p * 5.1 + vec2(s * 0.03, -s * 0.08)) * 0.2;
	m = smoothstep(0.35, 0.85, m);
	vec3 color = vec3(0.014, 0.002, 0.032) * m * mist;
	// Specks: at most one per cell, at a random spot, drifting slowly.
	float cell_size = max(14.0, speck_radius * 6.0);
	vec2 q = px / cell_size + vec2(s * 0.02, s * 0.008);
	vec2 cell = floor(q);
	float h = void_hash(cell);
	if (h > 1.0 - 0.06 * stars) {
		vec2 spot = vec2(void_hash(cell + 17.3), void_hash(cell + 41.7)) * 0.6 + 0.2;
		float d = length((fract(q) - spot) * cell_size);
		float twinkle = 0.55 + 0.45 * sin(t * 1.7 + h * 60.0);
		color += vec3(0.7, 0.6, 1.0) * step(d, speck_radius) * twinkle * 0.7;
	}
	return color;
}

// The colour at full saturation and brightness (brightest channel 1).
vec3 void_full_hue(vec3 c) {
	return c / max(max(c.r, max(c.g, c.b)), 0.0001);
}
