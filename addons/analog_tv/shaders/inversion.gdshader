// Inversion: on, the active video is negative (each channel 255-v, so colours turn complementary). It runs before
// the sync stages, so the blanking they add is never inverted.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform bool on = false;

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	vec3 v = px(src, p.x, p.y);
	COLOR = outc(on ? 255.0 - v : v);
}
