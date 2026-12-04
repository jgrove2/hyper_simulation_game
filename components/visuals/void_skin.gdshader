// A void's skin: a body that reflects no light. Unshaded near black (no
// toon bands, no highlights, no shadows on it), a thin violet rim glow on
// the silhouette with a slow noise pulse, and inside, a faint drifting mist
// with pinprick specks fixed in screen space (void_layers.gdshaderinc).
//
// Inside a PixelModel capture ([member draw_layers] off) the inside is left
// pure black so pixel_display.gdshader can find it and paint the mist and
// specks itself, in screen space; the rim is drawn here, as pixel art.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled;

#include "res://components/visuals/void_layers.gdshaderinc"

// Same names as toon_model.gdshader, so PixelModel's recolour, glow and hit
// flash calls work on both. albedo is unused: the skin stays black.
uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 0.0);
uniform vec3 light_direction = vec3(-0.35, -0.7, -0.6);

uniform vec4 void_color : source_color = vec4(0.0196, 0.0, 0.0314, 1.0);
uniform vec4 rim_color : source_color = vec4(0.54, 0.235, 1.0, 1.0);
// An appearance's skin shade tints the rim (alpha 0 = no tint).
uniform vec4 skin_tint : source_color = vec4(0.0);
uniform float rim_strength = 1.0;
// How far in from the silhouette the rim reaches (0..1 of the turn away).
uniform float rim_width : hint_range(0.01, 1.0) = 0.3;
uniform float mist_strength = 1.0;
uniform float star_density = 1.0;
uniform float drift_speed = 1.0;
// On: draw the mist and specks here (the model is drawn straight into the
// scene). Off: inside a pixel capture, keep the inside pure black.
uniform bool draw_layers = false;
// Brightest the rim may get, below the bloom threshold so only the eyes
// bloom (PixelModel sets it per copy).
uniform float rim_cap = 0.8;

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = smoothstep(1.0 - rim_width, 1.0, 1.0 - facing);
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float pulse = 0.7 + 0.3 * void_noise(world.xy * 4.0 + world.zx * 2.0 + vec2(TIME * 0.35 * drift_speed));
	vec3 tint = rim_color.rgb;
	if (skin_tint.a > 0.0) {
		tint = mix(tint, void_full_hue(skin_tint.rgb) * max(rim_color.r, max(rim_color.g, rim_color.b)), 0.6);
	}
	vec3 glow = tint * rim * rim_strength * pulse;
	vec3 color;
	if (draw_layers) {
		color = void_color.rgb + min(glow, vec3(rim_cap))
			+ void_layers(FRAGCOORD.xy, TIME, mist_strength, star_density, drift_speed, 1.0);
	} else {
		color = min(glow, vec3(rim_cap));
	}
	ALBEDO = mix(color, flash_color.rgb, flash_color.a);
}
