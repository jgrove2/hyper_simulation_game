// toon_model.gdshader for single-layer cloth (ClothCloak): both faces are
// drawn, and a back face is lit as if its normal pointed the other way, so
// the inside of a cape shades like the outside.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

#define TWO_SIDED
#include "res://components/visuals/toon_model.gdshaderinc"
