// Head-end scrambling of the picture, before it is sent (mode, an index into AnalogTVSettings.ENCODINGS; the sync
// is left alone, the set locks as usual). The keys change every frame.
//   2 Discret 11: each line delayed by 0, 0.9 or 1.8 µs (0, 6 or 12 px), black showing before it.
//   3 Nagravision Syster: the lines sent in the order syster.gdshader gives (half of them over 19 lines out of place).
//   4 Videocrypt: each line cut at a random point in its middle 76% and its two parts swapped.
// Anything else passes the picture through (sync suppression scrambles the sync instead, in the H-sync stages).
// Over these three the decoder, with no card in it, puts up its message (osd, drawn by analog_tv.gd).
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform sampler2D order : filter_nearest;
uniform sampler2D osd : filter_nearest;
uniform int mode = 0;
uniform int seed = 0;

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
	} else {
		c = px(src, p.x, p.y);
	}
	if (mode >= 2) {
		vec4 m = texture(osd, (vec2(p) + 0.5) / vec2(float(W), float(H)));
		c = mix(c, m.rgb * 255.0, m.a);
	}
	COLOR = outc(c);
}
