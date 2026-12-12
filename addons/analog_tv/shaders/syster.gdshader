// Nagravision Syster's line order (H×2, row 1 unused): the encoder holds BUF lines; for each line it sends, a key
// table picks one of them, and the next line of the picture takes its place. The table has 256 entries, read at
// (r + (2 k + 1) i) mod 256 for the i-th line sent, with r and k new every frame. Each line runs the encoder from the
// top of the field itself.
//   Row 0, column y: the picture line sent as line y (9 bits).
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"

uniform int seed = 0;
uniform bool on = false;

const int BUF = 32;

void fragment() {
	ivec2 p = pix(UV, ivec2(H, 2));
	if (!on || p.y != 0) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else {
		int r = int(floor(256.0 * rnd(seed, 0, 31))), k = int(floor(128.0 * rnd(seed, 0, 32)));
		int buf[BUF];
		for (int j = 0; j < BUF; j++) buf[j] = j;
		int next = BUF, line = 0;
		for (int i = 0; i <= p.x; i++) {
			int slot = int(floor(float(BUF) * rnd(0, (r + (2 * k + 1) * i) % 256, 30)));
			// Towards the end of the field the buffer runs out of lines; the next one still held goes instead.
			for (int j = 0; j < BUF && buf[slot] < 0; j++) slot = (slot + 1) % BUF;
			line = buf[slot];
			buf[slot] = next < H ? next : -1;
			next++;
		}
		COLOR = put24(line);
	}
}
