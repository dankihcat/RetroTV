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

// Encoded channel: the blanking is raised by at least enc_lift of the way to white, and a white stripe cuts each sync
// pulse in two: a short tip (5 columns), white (13), then a long tip (12).
uniform bool enc = false;
uniform float enc_lift = 0.3;  // how far: 0.3, or 0.6 while the video is negative

// Level along the line: picture luma, or the blanking interval, which rises as a whole as s grows, from black up to
// white at s = 1, the sync tip 56 below the porches all the way.
float line_lum(sampler2D t, int u, int y, float s) {
	u = wrap(u);
	if (u < W) return luma(px(t, u, y));
	float lift = 219.0 * (enc ? max(s, enc_lift) : s);
	int q = u - S0;
	if (q < 0 || q >= SW) return 16.0 + lift;
	if (enc && q >= 5 && q < 18) return 235.0;
	return -40.0 + lift;
}
