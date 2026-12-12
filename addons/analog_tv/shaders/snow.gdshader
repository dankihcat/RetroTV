// Snow: band-limited noise (each sample leans .55 on the one before it, so the grains streak a little sideways),
// the picture fading under it and losing its colour above ~77%.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float s = 0.0;
uniform int seed = 0;
uniform bool on = false;
// Above 1 the result is stretched around mid-grey, snow or not: the hard, contrasty picture of a set whose AGC has
// lost the signal.
uniform float contrast = 1.0;

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	vec3 c = px(src, p.x, p.y);
	if (!on) {
		COLOR = outc(128.0 + (c - 128.0) * contrast);
	} else {
		// The web version runs n = .55n + 115·random along the line from n = 128; the terms older than
		// 16 samples weigh under .55^16 ≈ 7e-5 and are dropped.
		float n = 128.0 * pow(0.55, float(p.x + 1));
		float w = 1.0;
		for (int j = p.x; j >= max(0, p.x - 16); j--) {
			n += 115.0 * w * rnd(seed, p.y, j);
			w *= 0.55;
		}
		float a = 0.8 * s, sat = max(0.0, 1.0 - s * 1.3), Y = luma(c);
		vec3 o = (Y + (c - Y) * sat) * (1.0 - a) + n * a * 1.05;
		COLOR = outc(128.0 + (o - 128.0) * contrast);
	}
}
