// V-sync loss: the field rolls, and in the gap between two fields the PAL field blanking interval (vbi.gdshaderinc)
// shows, only the active part of each line on screen, with the reception noise (rf_noise.gdshaderinc) and the zigzag (zigzag.gdshaderinc) on it. The
// blanking level and the sync tips rise with the slider, as in H-sync loss.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"
#include "res://addons/analog_tv/shaders/vbi.gdshaderinc"
#include "res://addons/analog_tv/shaders/rf_noise.gdshaderinc"
#include "res://addons/analog_tv/shaders/zigzag.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform sampler2D black : filter_nearest;
uniform float s = 0.0;
uniform int off = 0;
uniform int seed = 0;
uniform bool on = false;

// Row of the rolled field shown on screen line y: a picture line, or (>= H) a line of the blanking interval.
int field_row(int y) {
	return (clamp(y, 0, H - 1) + off) % (H + GAP);
}

// Screen line y at column x. The blanking interval shows at its own level, raised as a whole, up to white at s = 1,
// and softened sideways like the line blanking; the black level's swing bo moves it with the picture.
vec3 line_at(int x, int y, float bo) {
	int sy = field_row(y);
	if (sy < H) return px(src, x, sy) - bo;
	float L = (float(sy - H) + 0.5) * 25.0 / float(GAP), v = 0.0;
	for (int k = -2; k <= 2; k++) v += float(3 - abs(k)) * vbi(clamp(x + k, 0, W - 1), clamp(y, 0, H - 1), L, 16.0, -40.0, seed);
	return rf(vec3(zz_over(v / 9.0 + 219.0 * s, x, sy)), x, sy) - bo;
}

void fragment() {
	ivec2 p = pix(UV, ivec2(W, H));
	if (!on) {
		COLOR = outc(px(src, p.x, p.y));
	} else {
		float bo = texture(black, vec2(0.5)).r * 320.0 - 64.0;
		bool gap = field_row(p.y) >= H;
		vec3 c = line_at(p.x, p.y, bo);
		// Where the picture meets the blanking interval, the edge is softened over the lines on either side.
		if ((field_row(p.y - 1) >= H) != gap || (field_row(p.y + 1) >= H) != gap)
			c = 0.25 * line_at(p.x, p.y - 1, bo) + 0.5 * c + 0.25 * line_at(p.x, p.y + 1, bo);
		COLOR = outc(c);
	}
}
