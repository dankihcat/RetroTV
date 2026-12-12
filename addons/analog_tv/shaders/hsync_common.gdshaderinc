// Line timing shared by the three H-sync passes (sync_smooth, sync_state, hsync). A line is
// [active W][front porch][sync][back porch]; u is the position along it and sync nominally starts at S0.
#include "res://addons/analog_tv/shaders/zigzag.gdshaderinc"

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
uniform float enc_lift = 0.6;  // how far
// H-sync loss: how far the blanking interval rises as a whole, from black up to white at 1. Only the H-sync loss
// setting raises it; noise, interference and the fine tuning unsettle the line sync but leave the levels alone.
uniform float lift = 0.0;

// Raised blanking, 0-1 of the way to white.
float blank_lift() {
	return enc ? max(lift, enc_lift) : lift;
}

// Level along the line: picture luma, or the blanking interval at 16 raised by blank_lift(), the sync tip 56 below
// the porches all the way, under the zigzag when tuned far high.
float line_lum(sampler2D t, int u, int y) {
	u = wrap(u);
	if (u < W) return luma(px(t, u, y));
	float l = 219.0 * blank_lift();
	int q = u - S0;
	float v = q < 0 || q >= SW ? 16.0 + l : (enc && q >= 5 && q < 18 ? 235.0 : -40.0 + l);
	return zz_over(v, u, y);
}
