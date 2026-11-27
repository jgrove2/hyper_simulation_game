shader_type spatial;
// Ground swoosh for SlashEffectComponent: a flat ring sector in the
// component's XZ plane, forward = -Z. Angles grow to the left, so t = 0 is
// the right edge of the arc and t = 1 the left edge. Every fragment snaps to
// the sprite pixel grid before it is tested, so edges step in whole pixels.
// mode 0 = sweep (bright leading edge and fading tail at `progress`),
// mode 1 = telegraph (outline plus a fill that grows out with `progress`).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform int mode = 0;
uniform vec4 color : source_color = vec4(1.0);
uniform float inner_radius = 0.3;
uniform float outer_radius = 1.4;
uniform float half_arc = 1.0472;
uniform float band_width = 0.4;
uniform float trail = 0.5;
uniform float progress = 0.0;
uniform float fade = 1.0;
uniform float pixel_size = 0.06;
uniform float outline_width = 0.06;

varying vec2 local_xz;

void vertex() {
	local_xz = VERTEX.xz;
}

void fragment() {
	vec2 p = (floor(local_xz / pixel_size) + 0.5) * pixel_size;
	float r = length(p);
	float ang = atan(-p.x, -p.y);
	float t = (ang + half_arc) / (2.0 * half_arc);
	if (r < inner_radius || r > outer_radius || t < 0.0 || t > 1.0) {
		discard;
	}
	float a = 0.0;
	if (mode == 0) {
		float behind = progress - t;
		float band = outer_radius - band_width;
		if (behind < 0.0 || behind > trail || r < band) {
			discard;
		}
		// Three flat steps for a pixel-art look: edge, body, tail.
		float tail = 1.0 - behind / trail;
		float radial = (r - band) / max(band_width, 0.001);
		a = tail > 0.85 ? 1.0 : (tail > 0.45 ? 0.8 : 0.5);
		a *= radial > 0.25 ? 1.0 : 0.7;
		ALBEDO = mix(color.rgb, vec3(1.0), tail > 0.85 ? 0.6 : 0.0);
	} else {
		float edge_dist = min(min(r - inner_radius, outer_radius - r), min(t, 1.0 - t) * 2.0 * half_arc * r);
		float fill_to = inner_radius + (outer_radius - inner_radius) * progress;
		if (edge_dist < outline_width) {
			a = 1.0;
		} else if (r < fill_to) {
			a = 0.3;
		} else {
			discard;
		}
		ALBEDO = color.rgb;
	}
	ALPHA = a * color.a * fade;
}
