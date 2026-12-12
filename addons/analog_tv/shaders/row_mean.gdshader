// Average luma of each picture row, for AnalogTVAudio's video buzz: drawn into a 1-pixel-wide viewport, one
// pixel per row.
shader_type canvas_item;
render_mode blend_disabled;

uniform sampler2D picture : filter_nearest;

const int TAPS = 45;

void fragment() {
	float sum = 0.0;
	for (int i = 0; i < TAPS; i++) {
		vec3 c = texture(picture, vec2((float(i) + 0.5) / float(TAPS), UV.y)).rgb;
		sum += dot(c, vec3(0.299, 0.587, 0.114));
	}
	COLOR = vec4(vec3(sum / float(TAPS)), 1.0);
}
