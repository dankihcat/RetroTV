// Tuned far high: grey and black zigzag interference lines over the whole signal, the picture (sharpness.gdshader,
// under its peaked edges), the line blanking and sync (hsync_common.gdshaderinc) and the field blanking (vroll,
// scope), zz_contour of the way. u is the position along the line (0-442), y the line of the field.
uniform float zz_contour = 0.0;
uniform float zz_t = 0.0;  // seconds of picture, for the zigzag's movement
uniform float zz_grow = 0.0;  // 0-1: the zigzag swells and hardens

// The zigzag's n-th turn: its row, about every 7.5 rows give or take 2.5, and its column offset, alternating
// between near 0 and 2-8 so the lines change direction at every turn.
float zz_y(int n) {
	return 7.5 * float(n) + 5.0 * (rnd(7, n, 1) - 0.5);
}

float zz_x(int n) {
	return (n & 1) == 1 ? 2.0 + 6.0 * rnd(7, n, 2) : 1.5 * rnd(7, n, 3);
}

// The lines run down the screen in a zigzag that races downwards: they turn every 3-12 lines, by 1-8 columns. As
// zz_grow rises they swell up to 12x with soft edges, and their levels overshoot past white and down below the
// blanking (0 V) and the sync tip, so the stripes clip to pure black and white and only the edges keep their ramp.
float zigzag(int u, int y) {
	float g = 1.0 + 11.0 * zz_grow;
	float zy = float(y) / g - 150.0 * zz_t;
	int turn = int(floor(zy / 7.5));
	if (zy < zz_y(turn)) turn--;
	else if (zy >= zz_y(turn + 1)) turn++;
	float zig = g * mix(zz_x(turn), zz_x(turn + 1), (zy - zz_y(turn)) / (zz_y(turn + 1) - zz_y(turn)));
	float edge = 0.35 + 0.45 * zz_grow;
	return mix(mix(18.0, -90.0, zz_grow), mix(115.0, 345.0, zz_grow),
			smoothstep(-edge, edge, sin(6.2832 * (float(u) + zig) / (5.0 * g))));
}

// A level of the blanking or the sync with the zigzag over it.
float zz_over(float level, int u, int y) {
	return zz_contour > 0.0 ? mix(level, zigzag(u, y), zz_contour) : level;
}
