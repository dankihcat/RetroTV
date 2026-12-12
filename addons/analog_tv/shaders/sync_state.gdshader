// H-sync pass 2 (H×2): the set's line oscillator, line by line. The adaptive slicer (darkest level in the gate
// + 10) fires on the first falling edge, an underdamped PI flywheel follows it, and the black-level clamp is keyed
// to where the set believes the back porch is. Each line depends on the one before, so the fragment for line y
// runs the loop from line 0 itself.
//   Row 0, column y: start of line y in line coordinates (9 bits) and its black-level offset o (15 bits).
//   Row 1, column 0: the hue error of the colour reference, sampled over the 20 lines in the middle of the field.
// jn (0-1, from snow) is noise on the sync pulses: each line jumps a few px at random, and now and then a burst
// throws it further, recovering over a few lines.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"
#include "res://addons/analog_tv/shaders/hsync_common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform sampler2D smooth_lum : filter_nearest;
uniform float s = 0.0;
uniform float jn = 0.0;
uniform int seed = 0;
uniform bool on = false;

const int TS = 20;
const int HT = 90;

float at(int u, int y) {
	return float(get24(texture(smooth_lum, (vec2(float(wrap(u)), float(y)) + 0.5) / vec2(float(P), float(H))).rgb)) / 128.0 - 64.0;
}

void fragment() {
	ivec2 p = pix(UV, ivec2(H, 2));
	if (!on || (p.y == 1 && p.x != 0)) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		int last = p.y == 0 ? p.x : H / 2 + TS / 2 - 1;
		// Encoded, with no sync to lock to, the oscillator runs at its own, slightly wrong frequency.
		float R = 60.0 + 40.0 * s, dr = enc ? max(0.8 * s, 0.8) : 0.8 * s;
		float ph = float(S0), fq = 0.0, o = 0.0, hs0 = 0.0, sp = 0.0;
		int line_start = 0;
		for (int y = 0; y <= last; y++) {
			int a = int(floor(ph - R)), b = int(ceil(ph + R));
			float mn = 1e9;
			for (int u = a; u <= b; u++) mn = min(mn, at(u, y));
			float th = mn + 10.0;
			float v0 = at(a, y), v1 = at(a + 1, y), v2 = at(a + 2, y);
			for (int u = a + 1; u <= b; u++) {
				float v3 = at(u + 2, y);
				if (v0 >= th && v1 < th && v2 < th && v3 < th) {
					float er = float(u) - ph;
					fq = clamp(fq + 0.022 * er, -3.0, 3.0);
					ph += 0.09 * er;
					break;
				}
				v0 = v1; v1 = v2; v2 = v3;
			}
			ph += fq + dr;
			int u0 = int(jsround(ph)) + BL - FP;
			float lk = 0.0;
			for (int q = 0; q < BP; q++) lk += line_lum(src, u0 - BP + q, y, s);
			// The clamp pulls the porch level it finds down towards black. Off the porch, on picture, the less stable
			// the sync the harder and faster it swings: the black level jumps from line to line.
			float porch = 16.0 + 219.0 * (enc ? max(s, enc_lift) : s), inst = enc ? 1.0 : s;
			float swing = (0.7 + 1.3 * inst) * (lk / float(BP) - porch);
			o += (0.7 * (porch - 16.0) + swing - o) * (0.2 + 0.3 * inst);
			int jt = 0;
			if (jn > 0.0) {
				if (rnd(seed, y, 1) < 0.012 * jn) sp = (rnd(seed, y, 2) < 0.5 ? -1.0 : 1.0) * (6.0 + 8.0 * rnd(seed, y, 3)) * jn;
				sp *= 0.75;
				jt = int(jsround((rnd(seed, y, 4) * 2.0 - 1.0) * 3.0 * jn + sp));
			}
			line_start = u0 + jt;
			if (abs(float(y) + 0.5 - float(H) / 2.0) < float(TS) / 2.0) hs0 += ph - float(S0);
		}
		if (p.y == 0) {
			int oq = clamp(int(jsround((o + 64.0) * 32.0)), 0, 32767);
			COLOR = put24(wrap(line_start) | (oq << 9));
		} else {
			float hue = TAU * hs0 / float(TS) / float(HT);
			COLOR = put24(int(jsround(fract(hue / TAU) * 16777215.0)));
		}
	}
}
