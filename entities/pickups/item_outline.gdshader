// The focus line of ItemOutline: colours the texels just outside an item's
// dark outline in its pixel capture (see pixel_display.gdshader).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D image : source_color, filter_nearest, repeat_disable;
uniform vec4 line_color : source_color = vec4(1.0);
// Thinnest the line may get, in screen pixels.
uniform float line_width = 2.0;

// Most texels the line grows to. With the dark outline: ItemCapture.MARGIN - 1.
const int MAX_TEXELS = 5;

void fragment() {
	ivec2 size = textureSize(image, 0);
	vec2 texel = UV * vec2(size);
	ivec2 p = clamp(ivec2(texel), ivec2(0), size - 1);
	// Screen pixels are this many texels wide.
	float scale = max(length(dFdx(texel)), length(dFdy(texel)));
	int thick = clamp(int(ceil(line_width * scale - 0.25)), 1, MAX_TEXELS);
	int reach = thick + 1;
	// City-block distance to the nearest texel of the item: 1 is its outline.
	int nearest = 100;
	for (int y = -reach; y <= reach; y++) {
		for (int x = -reach; x <= reach; x++) {
			int far = abs(x) + abs(y);
			if (far <= reach && far < nearest) {
				ivec2 q = p + ivec2(x, y);
				if (q.x >= 0 && q.y >= 0 && q.x < size.x && q.y < size.y && texelFetch(image, q, 0).a >= 0.5) {
					nearest = far;
				}
			}
		}
	}
	if (nearest < 2 || nearest > reach) {
		discard;
	}
	ALBEDO = line_color.rgb;
	ALPHA = 1.0;
}
