// H-sync pass 2 (H×2): the set's line oscillator, line by line. As in a real set, the sync slicer cuts at a fixed
// depth above a peak detector that holds the darkest level seen, charging at once and leaking back over about a
// field; of the stretches under that level starting in the gate (at least 3 columns) it takes the first whose length
// is nearest a sync pulse's, and fires on its falling edge; an underdamped PI flywheel follows it, and the black-level
// clamp is keyed to where the set believes the back porch is. A line with nothing dark enough gives no pulse, and the
// oscillator runs on at its own frequency. Each line depends on the one before, so the fragment for line y runs the
// loop from line 0 itself.
//   Row 0, column y: start of line y in line coordinates (9 bits) and its black-level offset o (15 bits).
//   Row 1, columns 0 and 1: the hue error of the colour reference (in turns), from the oscillator's phase error over
//   the first and the last TS lines of the field; hsync turns the hue from the one to the other down the picture.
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
const int HT = 90;  // phase error, in columns, that turns the hue a full turn
// Line sync loss: now and then the flywheel is knocked out of lock and slips a whole line (a cycle slip), at 15-40
// columns a line, ignoring the slicer until it is round; at s = 1 that starts on 1 line in SLIP_LINES.
const float SLIP_LINES = 300.0;
// A quarter of the sync pulse's depth: shallow enough that a clean sync edge fires at the same column as at lock.
const float SLICE = 15.0;
const int PK_STEP = 3;  // the peak detector reads every 3rd column of the 3-column average
const int RUN_MAX = 40;  // how far past the gate a stretch is measured, longer than a sync pulse

float at(int u, int y) {
	return float(get24(texture(smooth_lum, (vec2(float(wrap(u)), float(y)) + 0.5) / vec2(float(P), float(H))).rgb)) / 128.0 - 64.0;
}

void fragment() {
	ivec2 p = pix(UV, ivec2(H, 2));
	if (!on || (p.y == 1 && p.x > 1)) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		int last = p.y == 0 ? p.x : (p.x == 0 ? TS - 1 : H - 1);
		// Encoded, with no sync to lock to, the oscillator runs at its own, slightly wrong frequency.
		float R = 60.0 + 40.0 * s, dr = enc ? max(0.8 * s, 0.8) : 0.8 * s;
		float ph = float(S0), fq = 0.0, o = 0.0, sp = 0.0, pk = 1e9;
		float slide = 0.0, rest = 0.0;
		float he = 0.0;
		int line_start = 0;
		for (int y = 0; y <= last; y++) {
			if (rest <= 0.0 && rnd(seed, y, 5) < s * s / SLIP_LINES) {
				rest = float(P);
				slide = (rnd(seed, y, 6) < 0.5 ? -1.0 : 1.0) * (15.0 + 25.0 * rnd(seed, y, 7));
			}
			float step = min(abs(slide), rest);
			ph += sign(slide) * step;
			rest -= step;
			float mn = 1e9;
			for (int u = 0; u < P; u += PK_STEP) mn = min(mn, at(u, y));
			pk = mn < pk ? mn : pk + (mn - pk) / float(H);
			float th = pk + SLICE;
			int a = int(floor(ph - R)), b = int(ceil(ph + R));
			int best = 1 << 20, edge = 0, run = 0, from = 0;
			bool was = at(a, y) < th, counting = false, found = false;
			for (int u = a + 1; u <= b + RUN_MAX + 1; u++) {
				bool under = u <= b + RUN_MAX && at(u, y) < th;
				if (counting && !under) {
					counting = false;
					if (run >= 3 && abs(run - SW) < best) { best = abs(run - SW); edge = from; found = true; }
				}
				if (under && !was && u <= b && rest <= 0.0) { from = u; run = 0; counting = true; }
				if (counting) run++;
				was = under;
			}
			if (found) {
				float er = float(edge) - ph;
				fq = clamp(fq + 0.022 * er, -3.0, 3.0);
				ph += 0.09 * er;
			}
			ph += fq + dr;
			if (p.x == 0 ? y < TS : y >= H - TS) he +=mod(ph - float(S0) + float(P) / 2.0, float(P)) - float(P) / 2.0;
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
		}
		if (p.y == 0) {
			int oq = clamp(int(jsround((o + 64.0) * 32.0)), 0, 32767);
			COLOR = put24(wrap(line_start) | (oq << 9));
		} else {
			COLOR = put24(int(jsround(fract(he / float(TS) / float(HT)) * 16777215.0)));
		}
	}
}
