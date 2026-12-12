// Sharpness control k (0-1): below .5 the narrow IF bandwidth of the web version's sharp() fades from the softness
// of its 12% to none (box blur plus ringing); above .5 the peaking circuit adds the luma's difference from its
// 5-px average, up to 2.5x, so edges over- and undershoot. At these strengths sharp() never reaches its vertical
// focus blur (that starts above 40%), so it is left out.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"
#include "res://addons/analog_tv/shaders/zigzag.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float k = 0.5;
// Tuned far high, the peaking runs away (k well above 1) and the picture breaks up into its vertical edges: it blends
// zz_contour of the way towards the zigzag interference lines (zigzag.gdshaderinc), carrying only the peaked edges.

vec3 box(int x, int y, int r) {
	x = clamp(x, 0, W - 1);
	int a = max(0, x - r), b = min(W - 1, x + r);
	vec3 sum = vec3(0.0);
	for (int q = a; q <= b; q++) sum += px(src, q, y);
	return sum / float(b - a + 1);
}

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	if (k < 0.5) {
		float s = 0.12 * (1.0 - k / 0.5);
		int r = int(jsround(5.0 * s)), q = 2 + int(jsround(3.0 * s));
		float ga = 1.2 * s;
		vec3 b0 = box(p.x, p.y, r), b1 = box(p.x - q, p.y, r), b2 = box(p.x - 2 * q, p.y, r), b3 = box(p.x - 3 * q, p.y, r);
		COLOR = outc(b0 - ga * (0.6 * (b1 - b2) - 0.3 * (b2 - b3)));
	} else {
		float a = 2.5 * (k - 0.5) / 0.5;
		int lo = max(0, p.x - 2), hi = min(W - 1, p.x + 2);
		float avg = 0.0;
		for (int q = lo; q <= hi; q++) avg += luma(px(src, q, p.y));
		avg /= float(hi - lo + 1);
		vec3 c = px(src, p.x, p.y);
		vec3 peaked = c + a * (luma(c) - avg);
		// The dark stripes and the contours' undershoots fool the sync slicer, more and more as the zigzag hardens:
		// the picture tears. The picture's colour rides on top, for as long as the colour killer lets it through.
		if (zz_contour > 0.0)
			peaked = mix(peaked, vec3(zigzag(p.x, p.y) + a * (luma(c) - avg)) + (c - luma(c)), zz_contour);
		COLOR = outc(peaked);
	}
}
