// Chroma shift: colour up to 14 px to the right of the luma, smeared over up to 9 px.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float s = 0.0;
uniform bool on = false;

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	if (!on) {
		COLOR = outc(px(src, p.x, p.y));
	} else {
		int cs = int(jsround(14.0 * s)), cb = int(jsround(4.0 * s));
		vec3 uv = vec3(0.0);
		for (int k = -cb; k <= cb; k++) {
			vec3 c = px(src, clamp(p.x - cs + k, 0, W - 1), p.y);
			float Y = luma(c);
			uv.xy += vec2(c.b - Y, c.r - Y);
		}
		COLOR = outc(shift_c(px(src, p.x, p.y), uv, cb));
	}
}
