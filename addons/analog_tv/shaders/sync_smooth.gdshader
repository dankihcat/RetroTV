// H-sync pass 1 (P×H): the level along each whole line averaged over 3 px, as the sync slicer sees it.
// Stored as 16 bits ((v+64)*128) in R and G.
shader_type canvas_item;
render_mode blend_disabled;
#include "res://addons/analog_tv/shaders/common.gdshaderinc"
#include "res://addons/analog_tv/shaders/hsync_common.gdshaderinc"

uniform sampler2D src : filter_nearest;
uniform float s = 0.0;
uniform bool on = false;

void fragment() {
	ivec2 p = pix(UV, ivec2(P, H));
	if (!on) {
		COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	} else if (enc && wrap(p.x) >= W - 2) {
		// Encoded channel: the split sync pulses never get through the slicer, so it can never lock to them; only the
		// picture's dark parts pull the line oscillator.
		COLOR = put24(clamp(int(round((zz_over(16.0 + 219.0 * blank_lift(), wrap(p.x), p.y) + 64.0) * 128.0)), 0, 65535));
	} else {
		float v = (line_lum(src, p.x, p.y) + line_lum(src, p.x + 1, p.y) + line_lum(src, p.x + 2, p.y)) / 3.0;
		COLOR = put24(clamp(int(round((v + 64.0) * 128.0)), 0, 65535));
	}
}
