// The PAL field blanking interval, shared by the V-roll stage and the waveform monitor. L is the position in the
// 25-line interval (0 = line 311): 2.5 lines of pre-equalising pulses, 2.5 of broad (field sync) pulses, 2.5 of
// post-equalising pulses, then lines 6-22: teletext on 7-15 and 20-21, insertion test signals on 17 (bar, 2T pulse,
// 5-step staircase) and 18 (multiburst). vbi() gives the active part of a line, x = (t-12 µs)·W/52, so the half-line
// pulses at 32 µs land at about 38% of the width.
const int GAP = 22;

int vx(float us) {
	return int(jsround((us - 12.0) * float(W) / 52.0));
}

bool in_range(int x, int a, int b) {
	return x >= a && x < b;
}

// seed and y pick the teletext bits.
float vbi(int x, int y, float L, float vb, float tip, int seed) {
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
