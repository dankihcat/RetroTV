// Interference: a diagonal herringbone whose strength drifts down the picture, a slow brightness wave, and short
// bright or dark sparks; the spark positions come from the script each frame (bars: y, x, length, height).
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float s = 0.0;
uniform float t = 0.0;
uniform int seed = 0;
uniform int bar_count = 0;
uniform vec4 bars[5];
uniform bool on = false;

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	vec3 c = px(src, p.x, p.y);
	if (!on) {
		COLOR = outc(c);
	} else {
		float x = float(p.x), y = float(p.y);
		float m = 1.0 - 0.25 * s * (0.5 + 0.5 * sin(y / float(H) * 6.283 - t * 1.3));
		float e = sin(y * 0.045 - t * 2.2);
		vec3 o = c * m + 70.0 * s * sin(x * 0.62 + y * 0.9 + t * 14.0) * e;
		for (int k = 0; k < bar_count; k++) {
			vec4 b = bars[k];
			if (y >= b.x && y < b.x + b.w && x >= b.y && x < min(float(W), b.y + b.z))
				o = vec3(rnd(seed, p.y, p.x) < 0.85 ? 240.0 : 30.0);
		}
		COLOR = outc(o);
	}
}
