// Draws a PixelModel's low-res capture on a camera-facing quad: one texel per
// pixel (nearest), transparent texels discarded, and a 1-texel outline around
// the silhouette. Discard (not alpha blend) keeps it in the opaque pass, so
// it sorts and occludes like any other mesh.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform sampler2D image : source_color, filter_nearest, repeat_disable;
uniform vec4 outline_color : source_color = vec4(0.06, 0.02, 0.1, 1.0);
uniform bool outline = true;
// Bright pixels (glowing eyes) bleed this much onto their 8 neighbours.
uniform float glow_halo : hint_range(0.0, 1.0) = 0.0;
// Brightness (max channel) a pixel needs to count as glowing.
uniform float glow_threshold : hint_range(0.0, 1.0) = 0.85;

// Pixels at least this bright (the eyes) are pushed past 1 by glow_boost so
// the scene's glow (bloom) picks them up and nothing else.
uniform float glow_boost = 1.0;

// Sun or moon light on the picture (PixelModel sets it from the scene's
// brightest DirectionalLight3D). Pixels glow_boost blooms ignore it.
uniform vec3 light_tint : source_color = vec3(1.0);

// Sorts the picture as if it were this many metres nearer to the camera,
// without moving it on screen (items lying in grass).
uniform float depth_pull = 0.0;

// A lying body's picture reaches under the ground: depth-test those pixels as
// if they lay on it (at ground_height), where the camera would see them.
uniform bool above_ground = false;
uniform float ground_height = 0.0;

void vertex() {
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 near = PROJECTION_MATRIX * (view + vec4(0.0, 0.0, depth_pull, 0.0));
	POSITION = PROJECTION_MATRIX * view;
	POSITION.z = near.z / near.w * POSITION.w;
}

float coverage(ivec2 p, ivec2 size) {
	if (p.x < 0 || p.y < 0 || p.x >= size.x || p.y >= size.y) {
		return 0.0;
	}
	return texelFetch(image, p, 0).a;
}

void fragment() {
	ivec2 size = textureSize(image, 0);
	ivec2 p = clamp(ivec2(UV * vec2(size)), ivec2(0), size - 1);
	vec4 c = texelFetch(image, p, 0);
	if (c.a < 0.5) {
		float near = max(
			max(coverage(p + ivec2(1, 0), size), coverage(p - ivec2(1, 0), size)),
			max(coverage(p + ivec2(0, 1), size), coverage(p - ivec2(0, 1), size)));
		if (!outline || near < 0.5) {
			discard;
		}
		c = outline_color;
	}
	if (glow_halo > 0.0) {
		vec3 glow = vec3(0.0);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				ivec2 q = p + ivec2(x, y);
				if ((x == 0 && y == 0) || coverage(q, size) < 0.5) {
					continue;
				}
				vec3 n = texelFetch(image, q, 0).rgb;
				if (max(n.r, max(n.g, n.b)) >= glow_threshold) {
					glow = max(glow, n);
				}
			}
		}
		c.rgb = mix(c.rgb, max(c.rgb, glow), glow_halo);
	}
	if (glow_boost > 1.0 && max(c.r, max(c.g, c.b)) >= glow_threshold) {
		c.rgb *= glow_boost;
	} else {
		c.rgb *= light_tint;
	}
	ALBEDO = c.rgb;
	DEPTH = FRAGCOORD.z;
	if (above_ground) {
		vec3 to_camera = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		float world_y = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
		if (world_y < ground_height && to_camera.y > 0.05) {
			vec4 clip = PROJECTION_MATRIX * vec4(VERTEX + VIEW * (ground_height - world_y) / to_camera.y + vec3(0.0, 0.0, depth_pull), 1.0);
			DEPTH = clip.z / clip.w;
		}
	}
}
