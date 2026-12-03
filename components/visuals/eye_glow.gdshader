// Soft, full-resolution glow drawn over a PixelModel's pixel-art eyes. A
// camera-facing quad with a radial falloff, added on top of the scene. It is
// not part of the pixel capture, so it stays smooth. PixelModel fades it
// out when the eyes turn away from the camera.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 glow_color : source_color = vec4(0.12, 0.64, 1.0, 1.0);
// Overall strength (PixelModel fades it as the eye turns away).
uniform float intensity = 1.0;
// Radius of the glow in metres.
uniform float radius = 0.08;
// Extra metres towards the camera (PixelModel already places it in front).
uniform float pull = 0.0;

void vertex() {
	vec4 center = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	vec4 view = center + vec4(VERTEX.xy * radius, 0.0, 0.0);
	view.z += pull;
	POSITION = PROJECTION_MATRIX * view;
}

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float halo = pow(max(1.0 - d, 0.0), 2.2);
	float core = pow(max(1.0 - d * 2.5, 0.0), 2.0);
	ALBEDO = mix(glow_color.rgb, vec3(1.0), core * 0.6);
	ALPHA = clamp((halo * 0.8 + core) * intensity, 0.0, 1.0);
}
