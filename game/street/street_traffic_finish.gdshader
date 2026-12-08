shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The same opaque, vertex-colored finish and mipmapped atlas as the static shell.
uniform sampler2D albedo_atlas : source_color, filter_linear_mipmap, repeat_enable;
instance uniform vec2 wheel_basis = vec2(1.0, 0.0);
instance uniform float brake_level = 0.0;

// Only the rim fans use this atlas tile. Rotate the sampling coordinates,
// not the fender, tire contact patch, geometry, or physics transform.
void vertex() {
	if (UV.y > 0.5 && UV.x < 0.48) {
		vec2 origin = vec2(0.25, 0.75);
		vec2 rim_uv = UV - origin;
		UV = origin + mat2(vec2(wheel_basis.x, wheel_basis.y),
			vec2(-wheel_basis.y, wheel_basis.x)) * rim_uv;
	}
	if (!OUTPUT_IS_SRGB) {
		vec3 c = COLOR.rgb;
		COLOR.rgb = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)),
			step(vec3(0.04045), c));
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * texture(albedo_atlas, UV).rgb;
	ROUGHNESS = 0.78;
	// No extra light, material, blend pass, or geometry.
	vec3 warm_lens = OUTPUT_IS_SRGB ? vec3(0.43, 0.060, 0.035) : vec3(0.43, 0.021, 0.012);
	EMISSION = warm_lens * brake_level * (1.0 - COLOR.a);
}
