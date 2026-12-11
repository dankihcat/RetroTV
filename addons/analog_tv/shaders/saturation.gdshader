// Colour loss: the colour difference scaled by k, which the script computes each frame (slow wobble plus the
// colour killer's chatter).
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float k = 1.0;

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	vec3 c = px(src, p.x, p.y);
	float Y = luma(c);
	COLOR = outc(Y + (c - Y) * k);
}
