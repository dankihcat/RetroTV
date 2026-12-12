// Reception noise, part of the signal: the H-sync stage adds it along each whole line, blanking and sync included,
// in line coordinates (so it tears and rolls with the picture), the V-roll stage to the field blanking lines, and
// the waveform monitor shows it. y is the line of the field (0-269 picture, from H on the field blanking), u the
// position along the line (0-442).
uniform float intf = 0.0;  // interference
uniform float intf_t = 0.0;
uniform int bar_count = 0;
uniform vec4 bars[5];  // sparks: field line, u, length, height in lines
uniform float snow = 0.0;
uniform int noise_seed = 0;

// Interference: a diagonal herringbone whose strength drifts down the picture, a slow brightness wave, and short
// bright or dark sparks. Snow: band-limited noise (each sample leans .55 on the one before it, so the grains streak
// a little sideways), the signal fading under it and losing its colour above ~77%.
vec3 rf(vec3 c, int u, int y) {
	float x = float(u), fy = float(y);
	if (intf > 0.0) {
		float m = 1.0 - 0.25 * intf * (0.5 + 0.5 * sin(fy / float(H) * 6.283 - intf_t * 1.3));
		float e = sin(fy * 0.045 - intf_t * 2.2);
		c = c * m + 70.0 * intf * sin(x * 0.62 + fy * 0.9 + intf_t * 14.0) * e;
		for (int k = 0; k < bar_count; k++) {
			vec4 b = bars[k];
			if (fy >= b.x && fy < b.x + b.w && x >= b.y && x < b.y + b.z)
				c = vec3(rnd(noise_seed, y, u) < 0.85 ? 240.0 : 30.0);
		}
	}
	if (snow > 0.0) {
		// The web version runs n = .55n + 115·random along the line; terms older than 16 samples weigh under
		// .55^16 ≈ 7e-5 and are dropped.
		float n = 0.0, w = 1.0;
		for (int j = u; j >= u - 16; j--) {
			n += 115.0 * w * rnd(noise_seed, y, j);
			w *= 0.55;
		}
		float a = 0.8 * snow, sat = max(0.0, 1.0 - snow * 1.3), Y = luma(c);
		c = (Y + (c - Y) * sat) * (1.0 - a) + n * a * 1.05;
	}
	return c;
}

// How much of the colour subcarrier's amplitude is left on field line y.
float rf_chroma(int y) {
	float m = 1.0 - 0.25 * intf * (0.5 + 0.5 * sin(float(y) / float(H) * 6.283 - intf_t * 1.3));
	return m * max(0.0, 1.0 - snow * 1.3) * (1.0 - 0.8 * snow);
}
