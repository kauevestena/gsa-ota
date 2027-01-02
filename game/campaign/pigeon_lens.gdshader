shader_type canvas_item;
render_mode unshaded;

// Integer row pairs keep the rounded requested pixel area exactly, while
// replacing the temporary straight rectangle with an irregular pigeon-splatter edge.
uniform int obstruction_width = 179;
void fragment() {
	int x = int(floor(UV.x * 640.0));
	int y = int(floor(UV.y * 360.0));
	int r = y % 180;
	int phase = r % 90;
	int wave = (phase < 45 ? phase - 22 : 67 - phase);
	int jitter = (r * 13) % 17 - 8;
	int bound = min(obstruction_width, 640 - obstruction_width);
	int shift = clamp(wave + jitter, -bound, bound);
	if (y >= 180) { shift = -shift; }
	if (x >= obstruction_width + shift) { discard; }
	float grain = fract(sin(dot(vec2(float(x / 3), float(y / 3)), vec2(127.1, 311.7))) * 43758.5453);
	float clump = fract(sin(dot(vec2(float(x / 17), float(y / 11)), vec2(269.5, 183.3))) * 43758.5453);
	vec3 mud = mix(vec3(0.43, 0.43, 0.37), vec3(0.84, 0.83, 0.73), 0.68 * clump + 0.32 * grain);
	COLOR = vec4(mud, 1.0);
}
