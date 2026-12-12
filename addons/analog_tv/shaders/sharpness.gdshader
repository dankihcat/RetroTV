// Sharpness control k (0-1): below .5 the narrow IF bandwidth of the web version's sharp() fades from the softness
// of its 12% to none (box blur plus ringing); above .5 the peaking circuit adds the luma's difference from its
// 5-px average, up to 2.5x, so edges over- and undershoot. At these strengths sharp() never reaches its vertical
// focus blur (that starts above 40%), so it is left out.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float k = 0.5;
// Tuned far high, the peaking runs away (k well above 1) and the picture breaks up into its vertical edges: contour
// blends towards a field of grey and black zigzag interference lines carrying only the peaked edges.
uniform float contour = 0.0;
uniform float t = 0.0;  // seconds of picture, for the zigzag's movement
uniform float grow = 0.0;  // 0-1: the zigzag swells and hardens

// The zigzag's n-th turn: its row, about every 7.5 rows give or take 2.5, and its column offset, alternating
// between near 0 and 2-8 so the lines change direction at every turn.
float zz_y(int n) {
	return 7.5 * float(n) + 5.0 * (rnd(7, n, 1) - 0.5);
}

float zz_x(int n) {
	return (n & 1) == 1 ? 2.0 + 6.0 * rnd(7, n, 2) : 1.5 * rnd(7, n, 3);
}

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
		// Under the contours, grey and black interference lines running down the screen in a zigzag that races
		// downwards: they turn every 3-12 lines, by 1-8 columns. As grow rises they swell up to 12x with soft
		// edges and turn black and white.
		float g = 1.0 + 11.0 * grow;
		float zy = float(p.y) / g - 150.0 * t;
		int turn = int(floor(zy / 7.5));
		if (zy < zz_y(turn)) turn--;
		else if (zy >= zz_y(turn + 1)) turn++;
		float zig = g * mix(zz_x(turn), zz_x(turn + 1), (zy - zz_y(turn)) / (zz_y(turn + 1) - zz_y(turn)));
		float edge = 0.35 + 0.45 * grow;  // the swelling lines keep soft edges
		// Towards the end the levels overshoot past black and white, so the stripes clip to pure black and white
		// and only the edges keep their soft ramp.
		float stripe = mix(mix(18.0, -90.0, grow), mix(115.0, 345.0, grow),
				smoothstep(-edge, edge, sin(6.2832 * (float(p.x) + zig) / (5.0 * g))));
		// The dark stripes and the contours' undershoots fool the sync slicer, more and more as the zigzag hardens:
		// the picture tears. The picture's colour rides on top, for as long as the colour killer lets it through.
		if (contour > 0.0) peaked = mix(peaked, vec3(stripe + a * (luma(c) - avg)) + (c - luma(c)), contour);
		COLOR = outc(peaked);
	}
}
