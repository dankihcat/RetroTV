// Line timing shared by the three H-sync passes (sync_smooth, sync_state, hsync). A line is
// [active W][front porch][sync][back porch]; u is the position along it and sync nominally starts at S0.
const int BL = 83;            // round(W*12/52): the 12 µs blanking interval
const int P = W + BL;         // one whole line
const int FP = 10;            // round(BL*.12)
const int SW = 30;            // round(BL*.36)
const int BP = BL - FP - SW;
const int S0 = W + FP;
const int B0 = S0 + SW + 6;   // colour burst start, round(BL*.075) after the sync
const int BN = 16;            // round(BL*.19)
const float FSC = 4.43 * 52.0 / float(W);

int wrap(int u) {
	return ((u % P) + P) % P;
}

// Level along the line: picture luma, or the blanking interval whose porches (16+90s) and sync tip (-40+150s)
// rise above black as s grows.
float line_lum(sampler2D t, int u, int y, float s) {
	u = wrap(u);
	if (u < W) return luma(px(t, u, y));
	int q = u - S0;
	return q >= 0 && q < SW ? -40.0 + 150.0 * s : 16.0 + 90.0 * s;
}
