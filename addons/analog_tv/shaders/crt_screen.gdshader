// A CRT screen for any mesh: the picture (AnalogTV's output) with faint scan lines and a darker rim, unlit, so it
// glows in a dark room. The 4:3 picture fills the height and loses a little at the sides on a wider screen, as
// overscan does. A screen whose own UVs point into a texture atlas can map the picture from its local x (across)
// and z (up) instead: set uv_source to Local XZ and x_range / z_range to the mesh's extent (its AABB).
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform sampler2D picture : source_color, filter_linear, repeat_disable;
uniform int uv_source : hint_enum("Mesh UV", "Local XZ") = 0;
uniform vec2 x_range = vec2(-1.0, 1.0);
uniform vec2 z_range = vec2(-1.0, 1.0);
uniform float screen_aspect = 1.333;
uniform bool flip_x = false;
uniform bool flip_y = false;
uniform float brightness = 1.0;
uniform int marker_line = -1;  // a picture line (0-269) to mark across the screen, for the waveform monitor

varying vec2 local_xz;

void vertex() {
	local_xz = VERTEX.xz;
}

void fragment() {
	vec2 uv = uv_source == 1
		? vec2((local_xz.x - x_range.x) / (x_range.y - x_range.x), 1.0 - (local_xz.y - z_range.x) / (z_range.y - z_range.x))
		: UV;
	if (flip_x) uv.x = 1.0 - uv.x;
	if (flip_y) uv.y = 1.0 - uv.y;
	vec2 rim = uv;
	uv.x = 0.5 + (uv.x - 0.5) * screen_aspect / (4.0 / 3.0);
	vec3 c = texture(picture, uv).rgb;
	float line = 0.88 + 0.12 * cos(uv.y * 270.0 * TAU);
	vec2 d = rim * 2.0 - 1.0;
	float vignette = clamp(1.0 - 0.35 * dot(d * d, d * d), 0.0, 1.0);
	ALBEDO = c * line * vignette * brightness;
	if (int(floor(uv.y * 270.0)) == marker_line && uv.x >= 0.0 && uv.x <= 1.0) ALBEDO = vec3(1.0, 0.85, 0.1);
}
