// Head-end scrambling of the picture, before it is sent (mode, an index into AnalogTVSettings.ENCODINGS; the sync
// is left alone, the set locks as usual). The keys change every frame.
//   2 Discret 11: each line delayed by 0, 0.9 or 1.8 µs (0, 6 or 12 px), black showing before it.
//   3 Nagravision Syster: the lines sent in the order syster.gdshader gives (half of them over 19 lines out of place).
//   4 Videocrypt: each line cut at a random point in its middle 76% and its two parts swapped. Its colour is unsteady
//     too: the hue is turned by vc_hue, which drifts and jumps from frame to frame, and differs from line to line with
//     the cut point (the cut breaks the colour subcarrier's phase); the saturation is scaled by vc_sat, which
//     flickers between about 55% and 125% (both set by analog_tv.gd).
// Anything else passes the picture through (sync suppression scrambles the sync instead, in the H-sync stages).
// Whatever the mode, the head end keeps the luma within PAL's range, black (16, the blanking level) to white (235):
// a full-range source's darker shades would otherwise sink below the blanking.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform sampler2D order : filter_nearest;
uniform int mode = 0;
uniform int seed = 0;
uniform float vc_hue = 0.0;
uniform float vc_sat = 1.0;

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	vec3 c;
	if (mode == 2) {
		int d = 6 * int(floor(3.0 * rnd(seed, p.y, 21)));
		c = p.x < d ? vec3(16.0) : px(src, p.x - d, p.y);
	} else if (mode == 3) {
		c = px(src, p.x, get24(texture(order, vec2(float(p.y) + 0.5, 0.5) / vec2(float(H), 2.0)).rgb));
	} else if (mode == 4) {
		int cut = int(float(W) * (0.12 + 0.76 * rnd(seed, p.y, 24)));
		c = px(src, (p.x + cut) % W, p.y);
		float a = vc_hue + (fract(float(cut) * 0.37) - 0.5) * 0.6, y0 = luma(c);
		float u = c.b - y0, v = c.r - y0, cs = cos(a) * vc_sat, sn = sin(a) * vc_sat;
		float u2 = u * cs - v * sn, v2 = u * sn + v * cs;
		c = vec3(y0 + v2, y0 - (0.299 * v2 + 0.114 * u2) / 0.587, y0 + u2);
	} else {
		c = px(src, p.x, p.y);
	}
	float y = luma(c);
	c += clamp(y, 16.0, 235.0) - y;
	COLOR = outc(c);
}
