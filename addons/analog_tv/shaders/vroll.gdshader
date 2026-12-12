// V-sync loss: the field rolls, and in the gap between two fields the PAL field blanking interval shows. L is the
// position in the 25-line interval (0 = line 311): 2.5 lines of pre-equalising pulses, 2.5 of broad (field sync)
// pulses, 2.5 of post-equalising pulses, then lines 6-22: teletext on 7-15 and 20-21, insertion test signals on 17
// (bar, 2T pulse, 5-step staircase) and 18 (multiburst). Only the active part of each line is on screen:
// x = (t-12 µs)·W/52, so the half-line pulses at 32 µs land at about 38% of the width. The blanking level (16+90s)
// and the sync tips (-40+150s) rise with the slider, as in H-sync loss.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform sampler2D black : filter_nearest;
uniform float s = 0.0;
uniform int off = 0;
uniform int seed = 0;
uniform bool on = false;

const int GAP = 22;

int vx(float us) {
	return int(jsround((us - 12.0) * float(W) / 52.0));
}

bool in_range(int x, int a, int b) {
	return x >= a && x < b;
}

float vbi(int x, int y, float L, float vb, float tip) {
	if (L < 2.5 || (L >= 5.0 && L < 7.5)) return in_range(x, vx(32.0), vx(34.35)) ? tip : vb;
	if (L < 5.0) return x < vx(27.3) || in_range(x, vx(32.0), vx(59.3)) ? tip : vb;
	int n = 6 + int(floor(L - 7.5));
	if ((n >= 7 && n <= 15) || n == 20 || n == 21) {
		int xs = x & ~1;
		if (xs < 16) return (xs >> 1) % 2 == 1 ? vb : 160.0;
		return rnd(seed, y, xs) < 0.5 ? vb : 160.0;
	}
	if (n == 17) {
		if (in_range(x, vx(14.0), vx(24.0)) || in_range(x, vx(26.0), vx(26.0) + 2)) return 235.0;
		for (int k = 0; k < 6; k++)
			if (in_range(x, vx(30.0 + float(k) * 5.0), vx(35.0 + float(k) * 5.0))) return 16.0 + float(k) * 44.0;
		return vb;
	}
	if (n == 18) {
		if (in_range(x, vx(14.0), vx(18.0))) return 235.0;
		float periods[6] = float[6](16.0, 8.0, 5.0, 4.0, 3.0, 2.0);
		for (int k = 0; k < 6; k++) {
			int a = vx(20.0 + float(k) * 6.0);
			if (in_range(x, a, a + vx(17.0) - vx(12.0))) return 126.0 + 60.0 * sin(6.2832 * float(x - a) / periods[k]);
		}
	}
	return vb;
}

// Row of the rolled field shown on screen line y: a picture line, or (>= H) a line of the blanking interval.
int field_row(int y) {
	return (clamp(y, 0, H - 1) + off) % (H + GAP);
}

// Screen line y at column x. The blanking interval shows at its own level, raised as a whole, up to white at s = 1,
// and softened sideways like the line blanking; the black level's swing bo moves it with the picture.
vec3 line_at(int x, int y, float bo) {
	int sy = field_row(y);
	if (sy < H) return px(src, x, sy) - bo;
	float L = (float(sy - H) + 0.5) * 25.0 / float(GAP), v = 0.0;
	for (int k = -2; k <= 2; k++) v += float(3 - abs(k)) * vbi(clamp(x + k, 0, W - 1), clamp(y, 0, H - 1), L, 16.0, -40.0);
	return vec3(v / 9.0 + 219.0 * s - bo);
}

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	if (!on) {
		COLOR = outc(px(src, p.x, p.y));
	} else {
		float bo = texture(black, vec2(0.5)).r * 320.0 - 64.0;
		bool gap = field_row(p.y) >= H;
		vec3 c = line_at(p.x, p.y, bo);
		// Where the picture meets the blanking interval, the edge is softened over the lines on either side.
		if ((field_row(p.y - 1) >= H) != gap || (field_row(p.y + 1) >= H) != gap)
			c = 0.25 * line_at(p.x, p.y - 1, bo) + 0.5 * c + 0.25 * line_at(p.x, p.y + 1, bo);
		COLOR = outc(c);
	}
}
