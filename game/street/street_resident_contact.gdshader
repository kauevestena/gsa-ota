shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

varying float contact;

void vertex() {
	contact = INSTANCE_CUSTOM.r;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float core = 1.0 - smoothstep(0.03, 1.00, dot(p, p));
	ALBEDO = vec3(0.047, 0.046, 0.041);
	ALPHA = core * contact * 0.53;
}
