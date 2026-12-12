// Chroma: the colour as a PAL set shows it, at every setting. The colour difference signals go through the set's
// low-pass filter, a causal RC, so a colour edge trails off to the right: its time constant is 0.85 px (0.12 µs, the
// 1.3 MHz of PAL) at 0, up to 2.2 px (about VHS's 0.5 MHz) at 1. A badly set luma delay line leaves the colour late,
// up to 7 px (1 µs). The PAL delay line averages each line's colour with the line before.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float s = 0.0;

const int TAPS = 12;

vec2 colour(int x, int y) {
	vec3 c = px(src, clamp(x, 0, W - 1), max(y, 0));
	float Y = luma(c);
	return vec2(c.b - Y, c.r - Y);
}

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	float tau = 0.85 + 1.35 * s;
	int cs = int(jsround(7.0 * s));
	vec2 uv = vec2(0.0);
	float n = 0.0;
	for (int k = 0; k < TAPS; k++) {
		float w = exp(-float(k) / tau);
		uv += w * (colour(p.x - cs - k, p.y) + colour(p.x - cs - k, p.y - 1));
		n += 2.0 * w;
	}
	COLOR = outc(shift_c(px(src, p.x, p.y), vec3(uv / n, 0.0), 0));
}
