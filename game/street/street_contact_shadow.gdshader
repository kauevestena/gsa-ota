shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// A low-cost grounding cue even when the whole street is in directional shade.
// Existing vehicle and sunlight shadows still draw normally.
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	vec2 corner = p * p;
	float falloff = 1.0 - smoothstep(0.30, 1.00, dot(corner, corner));
	float core = 1.0 - smoothstep(0.00, 0.70, dot(p, p));
	ALBEDO = vec3(0.035, 0.045, 0.043);
	ALPHA = 0.240 * falloff + 0.150 * core;
}
