// Overload: values above the threshold fold back towards black; past s=.7 the picture crossfades into the full
// negative (each channel 255-v, so colours turn complementary).
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float s = 0.0;
uniform bool on = false;

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	vec3 v = px(src, p.x, p.y);
	if (!on) {
		COLOR = outc(v);
	} else {
		float th = 255.0 - 180.0 * min(1.0, s / 0.7), m = clamp((s - 0.7) / 0.3, 0.0, 1.0);
		vec3 f = mix(max(vec3(0.0), 2.0 * th - v), v, step(v, vec3(th)));
		COLOR = outc((1.0 - m) * f + m * (255.0 - v));
	}
}
