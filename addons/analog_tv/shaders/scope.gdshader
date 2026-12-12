// Waveform monitor ((P*SC)×SH): one line of the signal as it comes into the set, as an oscilloscope triggered on
// the line sync draws it, from just before the sync to the end of the next line's picture, 10 µs a division
// across and 100 mV a division up. The trace is the luma with the porches, the sync and, on an encoded channel, the
// raised blanking, the split sync and the dashes in the front porch, with the snow and the interference on all of
// it; the colour subcarrier, too fast to follow, shows as a band around it as wide as the chroma (the colour burst,
// the picture's colour, the encoded front porch burst). line is a screen line: with the field rolled, it may show a
// line of the field blanking (vbi.gdshaderinc), equalising and broad pulses, teletext or test signals.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"
#include "res://addons/analog_tv/shaders/hsync_common.gdshaderinc"
#include "res://addons/analog_tv/shaders/vbi.gdshaderinc"
#include "res://addons/analog_tv/shaders/rf_noise.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform int line = 0;
uniform int enc_scroll = 0;
uniform float chroma_gain = 1.0;  // the colour signal's strength: colour loss, tuning
// The rolled field (as in vroll.gdshader): on, how many lines it has rolled, how far its blanking is raised.
uniform bool v_on = false;
uniform int v_off = 0;
uniform float v_lift = 0.0;
uniform int v_seed = 0;

const int SC = 2;            // screen pixels a sample
const float SH = 240.0;
const int U0 = W - 6;        // first sample shown: the end of the picture
const float VMIN = -70.0, VMAX = 290.0;
const float MV = 219.0 / 700.0;  // levels per mV: blanking (16) is 0 V, white (235) 0.7 V
const float US = float(W) / 52.0;  // samples per µs

// A line of the field blanking at w: its pulses timed from the line sync (t in µs), its active part from vbi().
float field_blank(int w, int fl) {
	float L = (float(fl - H) + 0.5) * 25.0 / float(GAP), vl = 219.0 * v_lift, tip = -40.0 + vl, vb = 16.0 + vl;
	float t = float(wrap(w - S0)) / US;
	if (L < 2.5 || (L >= 5.0 && L < 7.5)) return t < 2.35 || (t >= 32.0 && t < 34.35) ? tip : vb;
	if (L < 5.0) return t < 27.3 || (t >= 32.0 && t < 59.3) ? tip : vb;
	if (t < 4.7) return tip;
	return w < W ? vbi(w, line, L, 16.0, -40.0, v_seed) + vl : vb;
}

// Level of field line fl at u, before the noise: a picture line, or (fl >= H) a line of the field blanking.
float clean(int u, int fl) {
	int w = wrap(u);
	if (fl >= H) return zz_over(field_blank(w, fl), w, fl);
	if (enc && w >= W - 3 && w <= W + 8 && (fl + enc_scroll) % 4 == 0) return 235.0;
	return line_lum(src, u, fl);
}

float level(int u, int fl) {
	return rf(vec3(clean(u, fl)), wrap(u), fl).x;
}

float chroma(int u, int fl) {
	if (fl >= H) return 0.0;
	int w = wrap(u);
	vec2 uv = vec2(0.0);
	if (w < W) {
		vec3 c = px(src, w, fl);
		float Y = luma(c);
		uv = vec2(0.492 * (c.b - Y), 0.877 * (c.r - Y));
	}
	if (enc && w >= W - 4 && w < S0) uv += vec2(-18.7, 78.9);
	if (w >= B0 && w < B0 + BN) uv = vec2(150.0 * MV, 0.0);
	return length(uv) * rf_chroma(fl) * chroma_gain;
}

void fragment() {
	vec2 q = UV * vec2(float(P * SC), SH);
	float upp = (VMAX - VMIN) / SH;
	float v = VMAX - q.y * upp;
	int i = int(floor(q.x / float(SC)));
	int u = U0 + i;
	int fl = v_on ? (line + v_off) % (H + GAP) : line;
	float a = level(u, fl), lo = a, hi = a;
	if (q.x - float(i * SC) < 1.0) {
		float b = level(u - 1, fl);
		lo = min(a, b);
		hi = max(a, b);
	}
	float c = chroma(u, fl);

	vec3 col = vec3(0.02, 0.045, 0.03);
	float mv = (v - 16.0) / MV;
	float gy = abs(mv - 100.0 * round(mv / 100.0)) * MV / upp;
	float t = (float(u - S0)) / US;
	float gx = abs(t - 10.0 * round(t / 10.0)) * US * float(SC);
	if (gy < 0.5 || gx < 0.5) col = vec3(0.07, 0.16, 0.09);
	if (abs(v - 16.0) < 0.5 * upp || abs(v - 235.0) < 0.5 * upp) col = vec3(0.13, 0.3, 0.16);
	if (c > 0.5 && v >= a - c && v <= a + c) col = mix(col, vec3(0.2, 0.75, 0.3), 0.45);
	if (v >= lo - 1.1 * upp && v <= hi + 1.1 * upp) col = vec3(0.55, 1.0, 0.62);
	COLOR = vec4(col, 1.0);
}
