// Banded (toon) shading for 3D character models that PixelModel captures.
// Unshaded on purpose: the light comes from light_direction (PixelModel copies
// the scene's sun into it), so the model looks the same in its private
// capture world as it would under the real sun, with hard colour bands that
// survive the pixelation.
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

#include "res://components/visuals/toon_model.gdshaderinc"
