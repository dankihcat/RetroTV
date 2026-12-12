// AGC: above 1 the picture is stretched around mid-grey, the hard, contrasty picture of a set whose AGC has lost the
// signal. (The snow itself is in the signal: rf_noise.gdshaderinc.)
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float contrast = 1.0;

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	COLOR = outc(128.0 + (px(src, p.x, p.y) - 128.0) * contrast);
}
