// Shared by every signal-chain stage. Each stage is a ColorRect filling a SubViewport; pixel values are handled
// in 0-255 like the web version, and every stage writes 8-bit RGB, which clamps and rounds exactly as its
// Uint8ClampedArray buffers do.
const int W = 360;
const int H = 270;

ivec2 pix(vec2 uv, ivec2 size) {
	return ivec2(floor(uv * vec2(size)));
}

// Nearest texel of t at (x, y), clamped to the edges, in 0-255.
vec3 px(sampler2D t, int x, int y) {
	ivec2 sz = textureSize(t, 0);
	ivec2 p = clamp(ivec2(x, y), ivec2(0), sz - 1);
	return texture(t, (vec2(p) + 0.5) / vec2(sz)).rgb * 255.0;
}

float luma(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

vec4 outc(vec3 c) {
	return vec4(clamp(c, 0.0, 255.0) / 255.0, 1.0);
}

// Math.round: halves go up.
float jsround(float x) {
	return floor(x + 0.5);
}

// Stands in for Math.random: a hash of the frame seed and two indices, uniform in [0, 1).
// (No local may be called s: the stages' uniform s would take its place in the generated code.)
uint pcg(uint v) {
	uint state = v * 747796405u + 2891336453u;
	uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
	return (word >> 22u) ^ word;
}

float rnd(int seed, int a, int b) {
	uint h = pcg(uint(seed) ^ pcg(uint(a) ^ pcg(uint(b) + 0x9e3779b9u)));
	return float(h >> 8u) / 16777216.0;
}

// Integers up to 24 bits stored exactly in the three 8-bit channels.
vec4 put24(int v) {
	return vec4(float(v & 255), float((v >> 8) & 255), float((v >> 16) & 255), 255.0) / 255.0;
}

int get24(vec3 c) {
	ivec3 b = ivec3(round(c * 255.0));
	return b.r | (b.g << 8) | (b.b << 16);
}

// Chroma/luma misregistration, as shiftC in the web version: B-Y and R-Y are taken cs px to the left and
// box-blurred over 2cb+1 px, while the luma stays in place. The caller supplies the colour at each column.
vec3 shift_c(vec3 here, vec3 uv_sum, int cb) {
	float Y = luma(here);
	float n = float(2 * cb + 1);
	float u = uv_sum.x / n, v = uv_sum.y / n;
	return vec3(Y + v, Y - (0.299 * v + 0.114 * u) / 0.587, Y + u);
}
