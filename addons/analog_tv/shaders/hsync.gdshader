// H-sync pass 3 (W×H): each line drawn from where the oscillator put its start, so the blanking interval (porches,
// sync tip, the olive PAL colour burst with its subcarrier dots) slides into view, the black-level offset applied,
// and the hue turned by the colour reference error. Where segments meet, a 1-2-3-2-1 kernel gives the edges a
// finite rise time; inside a segment the line is untouched.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"
#include "res://addons/analog_tv/shaders/hsync_common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform sampler2D state : filter_nearest;
uniform float s = 0.0;
uniform bool on = false;

// Colour and segment (0 picture, 1 porch, 2 sync tip, 3 burst) of screen column x.
vec4 seg(int x, int y, int start, float o, float hc, float hs, vec3 burst) {
	int u = wrap(start + x);
	if (u < W) {
		vec3 c = px(src, u, y);
		float Y = luma(c), U = 0.492 * (c.b - Y), V = 0.877 * (c.r - Y);
		float U2 = U * hc - V * hs, V2 = U * hs + V * hc;
		return vec4(clamp(vec3(Y + 1.14 * V2, Y - 0.395 * U2 - 0.581 * V2, Y + 2.032 * U2) - o, 0.0, 255.0), 0.0);
	}
	float lv = line_lum(src, u, y, s) - o;
	if (u >= B0 && u < B0 + BN) {
		float w = 8.0 * sin(6.2832 * FSC * float(u - B0) + float(y) * 1.571);
		return vec4(clamp(lv + burst + w, 0.0, 255.0), 3.0);
	}
	int q = u - S0;
	return vec4(vec3(clamp(lv, 0.0, 255.0)), q >= 0 && q < SW ? 2.0 : 1.0);
}

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	if (!on) {
		COLOR = outc(px(src, p.x, p.y));
	} else {
		vec2 ssz = vec2(float(H), 2.0);
		int st = get24(texture(state, (vec2(float(p.y), 0.0) + 0.5) / ssz).rgb);
		int start = st & 511;
		float o = float(st >> 9) / 32.0 - 64.0;
		float hue = float(get24(texture(state, vec2(0.5, 1.5) / ssz).rgb)) / 16777215.0 * TAU;
		float hc = cos(hue), hs = sin(hue);
		// Burst tint (olive) as Y offset + U,V, turned by the same reference error.
		float bY = 17.9, bU = -23.6 * hc - 8.9 * hs, bV = -23.6 * hs + 8.9 * hc;
		vec3 burst = vec3(bY + 1.14 * bV, bY - 0.395 * bU - 0.581 * bV, bY + 2.032 * bU);
		vec4 here = seg(p.x, p.y, start, o, hc, hs, burst);
		bool edge = false;
		for (int k = -2; k <= 2; k++) {
			int q = p.x + k;
			if (q >= 0 && q < W && seg(q, p.y, start, o, hc, hs, burst).a != here.a) edge = true;
		}
		if (!edge) {
			COLOR = outc(here.rgb);
		} else {
			vec3 sum = vec3(0.0);
			float n = 0.0;
			for (int k = -2; k <= 2; k++) {
				float wt = float(3 - abs(k));
				sum += wt * seg(clamp(p.x + k, 0, W - 1), p.y, start, o, hc, hs, burst).rgb;
				n += wt;
			}
			COLOR = outc(sum / n);
		}
	}
}
