// A void's skin: a body that reflects no light. Flat unshaded black (no
// toon bands, no highlights, no shadows on it), not even tinted by fog.
// rim_strength above 0 adds a violet rim glow on the silhouette that pulses
// slowly; the game leaves it at 0 (pure black).
//
// Skin under worn clothes is not drawn, so it can't poke through them as the
// body moves: the body's vertex colours hold one bit per garment
// (tools/blender/bake_clothing_mask.py, stored inverted so white = none) and
// ClothingVisualComponent sets clothing_mask to the bits of what is worn.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;

// Same names as toon_model.gdshader, so PixelModel's recolour, glow and hit
// flash calls work on both. albedo is unused: the skin stays black.
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec3 light_direction = vec3(-0.35, -0.7, -0.6);

uniform vec4 rim_color : source_color = vec4(0.54, 0.235, 1.0, 1.0);
// An appearance's skin shade tints the rim (alpha 0 = no tint).
uniform vec4 skin_tint : source_color = vec4(0.0);
uniform float rim_strength = 1.0;
// How far in from the silhouette the rim reaches (0..1 of the turn away).
uniform float rim_width : hint_range(0.01, 1.0) = 0.3;
// Brightest the rim may get, below the bloom threshold so only the eyes
// bloom (PixelModel sets it per copy).
uniform float rim_cap = 0.95;
// Garment bits (EquipmentData.hides_body) of the clothes worn; 0 = all skin.
uniform int clothing_mask = 0;

varying flat int hidden;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x),
		u.y);
}

void vertex() {
	ivec3 bytes = ivec3(round((vec3(1.0) - COLOR.rgb) * 255.0));
	hidden = (bytes.r | (bytes.g << 8) | (bytes.b << 16)) & clothing_mask;
}

void fragment() {
	if (hidden != 0) {
		discard;
	}
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = smoothstep(1.0 - rim_width, 1.0, 1.0 - facing);
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float pulse = 0.7 + 0.3 * value_noise(world.xy * 4.0 + world.zx * 2.0 + vec2(TIME * 0.35));
	vec3 tint = rim_color.rgb;
	if (skin_tint.a > 0.0) {
		vec3 hue = skin_tint.rgb / max(max(skin_tint.r, max(skin_tint.g, skin_tint.b)), 0.0001);
		tint = mix(tint, hue * max(rim_color.r, max(rim_color.g, rim_color.b)), 0.6);
	}
	vec3 color = min(tint * rim * rim_strength * pulse, vec3(rim_cap));
	ALBEDO = mix(color, flash_color.rgb, flash_color.a);
}
