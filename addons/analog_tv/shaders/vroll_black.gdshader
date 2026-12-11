// V-sync helper (1×1): the set takes its black-level reference in the last 8 lines of its own vertical retrace;
// once the picture rolls, those lines carry picture instead of blanking. The level found there is eased in over
// about a tenth of a second by alpha blending into this never-cleared pixel ((o+16)/192 in R).
shader_type canvas_item;
render_mode blend_mix;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float s = 0.0;
uniform int off = 0;
uniform float ease = 1.0;

const int GAP = 22;  // round(H*25/312.5): the 25 blanking lines in screen lines

void fragment() {
	int period = H + GAP;
	float vb = 16.0 + 90.0 * s, L = 0.0;
	for (int q = 1; q <= 8; q++) {
		int sy = ((off - q) % period + period) % period;
		if (sy < H) {
			float row = 0.0;
			for (int x = 0; x < W; x++) row += luma(px(src, x, sy));
			L += row / float(W);
		} else {
			L += vb;
		}
	}
	float o = 0.7 * (L / 8.0 - 16.0);
	COLOR = vec4(clamp((o + 16.0) / 192.0, 0.0, 1.0), 0.0, 0.0, ease);
}
