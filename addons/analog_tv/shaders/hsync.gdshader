// H-sync pass 3 (W×H): each line drawn from where the oscillator put its start, so the blanking interval (porches,
// sync tip, the olive PAL colour burst with its subcarrier dots) slides into view, the black-level offset applied,
// and the hue turned by the colour reference error, from top to bottom. Where segments meet, a 1-2-3-2-1 kernel gives
// the edges a finite rise time; inside a segment the line is untouched.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"
#include "res://addons/analog_tv/shaders/hsync_common.gdshaderinc"
#include "res://addons/analog_tv/shaders/rf_noise.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform sampler2D state : filter_nearest;
uniform float s = 0.0;
uniform bool on = false;
// Line sync lost altogether (the far ends of the fine tuning): every line starts `slip` columns later than the one
// above, so the picture leans, and `drift` runs it sideways.
uniform int slip = 0;
uniform float drift = 0.0;
uniform int enc_scroll = 0;  // encoded channel: lines the front porch dashes have run up
// The decoder's message (Discret 11, Syster, Videocrypt), a prerendered image laid over the picture here, past the
// point the scope takes its signal from: it is the set's picture that shows it, not the signal.
uniform sampler2D osd : filter_nearest;
uniform bool osd_on = false;

vec3 picture(int x, int y) {
	vec3 c = px(src, x, y);
	if (!osd_on) return c;
	vec4 m = texelFetch(osd, ivec2(x, y), 0);
	return mix(c, m.rgb * 255.0, m.a);
}

// Colour and segment (0 picture, 1 porch, 2 sync tip, 3 burst; encoded: 4 the white stripe in the sync pulse, 5 the
// front porch burst, 6 its dashes) of screen column x. Where the segment changes, fragment() softens the edge.
vec4 seg(int x, int y, int start, float o, float hc, float hs, vec3 burst) {
	int u = wrap(start + x);
	// Encoded channel: a second burst, chroma only, on the front porch, reaching 4 columns into the picture. It shows
	// red: half a full red's chroma (U -18.7, V 78.9), with no luma in it, its hue turned like the picture's.
	bool enc_burst = enc && u >= W - 4 && u < S0;
	float cU = -18.7 * hc - 78.9 * hs, cV = -18.7 * hs + 78.9 * hc;
	vec3 chroma = vec3(1.14 * cV, -0.395 * cU - 0.581 * cV, 2.032 * cU);
	// The blanking shows at its own, raised level, but the clamp's swings off it (where it lands on picture instead of
	// the porch) move it with the picture.
	float swing = o - 0.7 * 219.0 * blank_lift();
	// In it, white dashes 1 line high and 3 lines apart, from 3 columns into the picture to the 8th of the porch,
	// running up the screen.
	if (enc_burst && u >= W - 3 && u <= W + 8 && (y + enc_scroll) % 4 == 0)
		return vec4(vec3(clamp(235.0 - swing, 0.0, 255.0)), 6.0);
	if (u < W) {
		vec3 c = picture(u, y);
		float Y = luma(c), U = 0.492 * (c.b - Y), V = 0.877 * (c.r - Y);
		float U2 = U * hc - V * hs, V2 = U * hs + V * hc;
		vec3 v = vec3(Y + 1.14 * V2, Y - 0.395 * U2 - 0.581 * V2, Y + 2.032 * U2) - o;
		return enc_burst ? vec4(clamp(v + chroma, 0.0, 255.0), 5.0) : vec4(clamp(v, 0.0, 255.0), 0.0);
	}
	float lv = line_lum(src, u, y) - swing;
	if (enc_burst) return vec4(clamp(lv + chroma, 0.0, 255.0), 5.0);
	if (u >= B0 && u < B0 + BN) {
		float w = 8.0 * sin(6.2832 * FSC * float(u - B0) + float(y) * 1.571);
		return vec4(clamp(lv + burst + w, 0.0, 255.0), 3.0);
	}
	int q = u - S0;
	float id = q >= 0 && q < SW ? (enc && q >= 5 && q < 18 ? 4.0 : 2.0) : 1.0;
	return vec4(vec3(clamp(lv, 0.0, 255.0)), id);
}

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	if (!on) {
		COLOR = outc(picture(p.x, p.y));
	} else {
		vec2 ssz = vec2(float(H), 2.0);
		int st = get24(texture(state, (vec2(float(p.y), 0.0) + 0.5) / ssz).rgb);
		int start = wrap((st & 511) - slip * p.y - int(drift));
		float o = float(st >> 9) / 32.0 - 64.0;
		// The hue error measured at the top and the bottom of the field, turning from the one to the other the short
		// way round down the picture.
		float h0 = float(get24(texture(state, vec2(0.5, 1.5) / ssz).rgb)) / 16777215.0;
		float h1 = float(get24(texture(state, vec2(1.5, 1.5) / ssz).rgb)) / 16777215.0;
		float f = clamp((float(p.y) - 9.5) / float(H - 20), 0.0, 1.0);
		float hue = (h0 + f * (fract(h1 - h0 + 0.5) - 0.5)) * TAU;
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
		// The reception noise rides on the whole line, at its place in the signal.
		int u = wrap(start + p.x);
		if (!edge) {
			COLOR = outc(rf(here.rgb, u, p.y));
		} else {
			vec3 sum = vec3(0.0);
			float n = 0.0;
			for (int k = -2; k <= 2; k++) {
				float wt = float(3 - abs(k));
				sum += wt * seg(clamp(p.x + k, 0, W - 1), p.y, start, o, hc, hs, burst).rgb;
				n += wt;
			}
			COLOR = outc(rf(sum / n, u, p.y));
		}
	}
}
