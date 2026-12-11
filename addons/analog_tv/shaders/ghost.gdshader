// Multipath echoes 5-22 px and twice that +3 px to the right, then the chroma delay of the uneven channel
// over the whole picture, echoes included.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float s = 0.0;
uniform bool on = false;

vec3 echo(int x, int y, int d1, int d2, float a1, float a2, float n) {
	vec3 c = (px(src, x, y) + a1 * px(src, max(0, x - d1), y) + a2 * px(src, max(0, x - d2), y)) * n;
	return roundEven(clamp(c, 0.0, 255.0));
}

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	if (!on) {
		COLOR = outc(px(src, p.x, p.y));
	} else {
		int d1 = int(jsround(5.0 + 17.0 * s)), d2 = d1 * 2 + 3;
		float a1 = 0.6 * s, a2 = 0.28 * s, n = 1.0 / (1.0 + a1 + a2);
		int cs = int(jsround(6.0 * s)), cb = s > 0.05 ? 1 : 0;
		vec3 uv = vec3(0.0);
		for (int k = -cb; k <= cb; k++) {
			vec3 c = echo(clamp(p.x - cs + k, 0, W - 1), p.y, d1, d2, a1, a2, n);
			float Y = luma(c);
			uv.xy += vec2(c.b - Y, c.r - Y);
		}
		COLOR = outc(shift_c(echo(p.x, p.y, d1, d2, a1, a2, n), uv, cb));
	}
}
