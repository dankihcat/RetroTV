// V-sync helper (1×1): the set takes its black-level reference in the last 8 lines of its own vertical retrace;
// once the picture rolls, those lines carry picture instead of blanking. The level found there is eased in over
// about a tenth of a second by alpha blending into this never-cleared pixel ((o+64)/320 in R, so it can darken all the way to black).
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
	float vb = 16.0 + 219.0 * s, L = 0.0;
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
	// Relative to the blanking level: a raised blanking is already clamped down line by line, by the H-sync stage.
	float o = 1.5 * (L / 8.0 - vb);
	COLOR = vec4(clamp((o + 64.0) / 320.0, 0.0, 1.0), 0.0, 0.0, ease);
}
