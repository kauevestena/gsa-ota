shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The same opaque, vertex-colored finish and mipmapped atlas as the static shell.
uniform sampler2D albedo_atlas : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D front_cabin : source_color, filter_linear_mipmap, repeat_disable;
instance uniform bool traffic_front_cabin = false;
instance uniform bool parked_estate_rear = false;
instance uniform vec4 survey_lens_light : source_color = vec4(0.0);
instance uniform float survey_lens_energy = 0.0;
instance uniform vec2 wheel_basis = vec2(1.0, 0.0);
instance uniform float brake_level = 0.0;
instance uniform vec2 chassis_lean_basis = vec2(1.0, 0.0);
instance uniform vec2 chassis_pitch_basis = vec2(1.0, 0.0);
instance uniform vec4 front_steer_basis = vec4(1.0, 0.0, 1.0, 0.0);

// Only the rim fans use this atlas tile. Rotate the sampling coordinates,
// not the fender, tire contact patch, geometry, or physics transform.
varying float painted_panel;
varying vec3 sedan_roof_press;

instance uniform bool cargo_live_role = false;
varying vec4 cargo_original;
instance uniform float delivery_turn = 0.0;
varying float delivery_lens_side;

void vertex() {
	// Dedicated tags for the original amber lenses; wheel steering tags
	// are ±1 and must never enter the independent light mask.
	delivery_lens_side = abs(UV2.y) == 0.25 ? UV2.y * 4.0 : 0.0;
	// Tag only the four existing radiator-pocket corners of the parked estate.
	// Its two triangles remain in the original opaque vehicle batch.
	bool radiator = parked_estate_rear && (
		(abs(abs(VERTEX.x) - 0.263) < 0.0001 && abs(VERTEX.y + 0.025) < 0.0001 && abs(VERTEX.z + 1.950) < 0.0001) ||
		(abs(abs(VERTEX.x) - 0.310) < 0.0001 && abs(VERTEX.y - 0.076) < 0.0001 && abs(VERTEX.z + 1.938) < 0.0001));
	// The rearmost quarter pane has no passenger seat. Restrict the
	// shelf to its rear-side atlas cell and stock quarter-pane vertices.
	bool estate_quarter = parked_estate_rear && abs(NORMAL.x) > 0.7 &&
		VERTEX.z > 0.99 && UV.x > 0.75 && UV.y < 0.25;
	// The existing sedan mouth has exactly these four inward corners.
	// Leave bumpers, other body styles, lamps, and all mesh arrays alone.
	bool sedan_grille = abs(VERTEX.z + 1.938) < 0.0001 && NORMAL.z < -0.9 && (
		(abs(abs(VERTEX.x) - 0.191) < 0.0001 && abs(VERTEX.y - 0.020) < 0.0001) ||
		(abs(abs(VERTEX.x) - 0.233) < 0.0001 && abs(VERTEX.y - 0.095) < 0.0001));
	// Match both rows of the compact backlight alone. The rear atlas
	// cell is also sampled by the sedan and wagon; leave it untouched.
	bool compact_heater = NORMAL.z > 0.75 && UV.x > 0.25 && UV.x < 0.5 && UV.y < 0.25 && (
		(abs(VERTEX.y - 0.3342) < 0.0001 && abs(VERTEX.z - 1.6472) < 0.0001) ||
		(abs(VERTEX.y - 0.69679) < 0.0001 && abs(VERTEX.z - 1.3643) < 0.0001));
	// The sedan and taxi share the shallow-raked rear pane. Select its
	// four exact glass corners, not the compact, estate or cargo windows.
	bool sedan_heater = NORMAL.z > 0.55 && NORMAL.z < 0.60 &&
		UV.x > 0.25 && UV.x < 0.5 && UV.y < 0.25 && (
		(abs(VERTEX.y - 0.32092) < 0.0001 && abs(VERTEX.z - 1.224) < 0.0001) ||
		(abs(VERTEX.y - 0.62981) < 0.0001 && abs(VERTEX.z - 0.7895) < 0.0001));
	// Only the two forward-facing triangles of the original compact bumper belt.
	bool compact_plate = NORMAL.z < -0.999 && abs(abs(VERTEX.x) - 0.576) < 0.0001 &&
		abs(VERTEX.z + 1.888) < 0.0001 &&
		(abs(VERTEX.y + 0.129) < 0.0001 || abs(VERTEX.y + 0.075) < 0.0001);
	cargo_original = cargo_live_role ? vec4(VERTEX, NORMAL.x) :
		(radiator ? vec4(VERTEX, 2.0) : (sedan_grille ? vec4(VERTEX, 1.50) :
		(compact_plate ? vec4(VERTEX, 1.125) :
		vec4(0.0, 0.0, 0.0, estate_quarter ? 1.75 : (compact_heater ? 1.25 : (sedan_heater ? 1.375 : 0.0))))));
	// The old sedan bonnet has a slightly weathered finish. Keep a
	// softer sky return on that entire stamped panel in direct sun.
	painted_panel = UV2.x == 2.125 ? 0.60 : step(1.5, UV2.x);
	sedan_roof_press = vec3(VERTEX.xz, step(2.5, UV2.x));
	// Car bodies roll very slightly around the low sprung chassis, not
	// around the tire contacts. Keep all geometry in the original batch.
	if (UV2.x > 0.5 && abs(chassis_lean_basis.y) > 0.0001) {
		mat2 roll = mat2(chassis_lean_basis, vec2(-chassis_lean_basis.y, chassis_lean_basis.x));
		vec2 pivot = vec2(0.0, -0.22);
		VERTEX.xy = pivot + roll * (VERTEX.xy - pivot);
		NORMAL.xy = roll * NORMAL.xy;
	}

	// Same sprung panels as the corner roll: the nose settles without
	// changing the angle or contact height of any wheel.
	if (UV2.x > 0.5 && abs(chassis_pitch_basis.y) > 0.0001) {
		mat2 pitch = mat2(chassis_pitch_basis, vec2(-chassis_pitch_basis.y, chassis_pitch_basis.x));
		vec2 pivot = vec2(-0.22, 0.0);
		VERTEX.yz = pivot + pitch * (VERTEX.yz - pivot);
		NORMAL.yz = pitch * NORMAL.yz;
	}

	// Keep both front hubs on the axle and the whole tire at road height.
	// Only yaw the front wheels, not their arches or the spinning rim UVs.
	if (abs(UV2.y) > 0.5) {
		bool left = UV2.y < 0.0;
		vec2 steer = left ? front_steer_basis.xy : front_steer_basis.zw;
		vec2 spindle = vec2(left ? -0.846 : 0.846, -1.2);
		mat2 turn = mat2(vec2(steer.x, -steer.y), vec2(steer.y, steer.x));
		VERTEX.xz = spindle + turn * (VERTEX.xz - spindle);
		NORMAL.xz = turn * NORMAL.xz;
	}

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

float box_ink(vec2 v, vec2 center, vec2 half_size) {
	vec2 d = abs(v - center) - half_size;
	return 1.0 - smoothstep(-0.022, 0.027, max(d.x, d.y));
}
float thick_line(vec2 v, vec2 a, vec2 b) {
	vec2 d = b-a;
	float t = clamp(dot(v-a,d)/dot(d,d), 0.0, 1.0);
	return 1.0 - smoothstep(0.042, 0.091, length(v-a-t*d));
}
float freight_icon(vec2 x) {
	vec2 t=vec2(0.0,0.34), l=vec2(-0.34,0.15), r=vec2(0.34,0.15), o=vec2(0.0,-0.04);
	vec2 lb=vec2(-0.34,-0.20), rb=vec2(0.34,-0.20), ob=vec2(0.0,-0.38);
	float a=max(max(thick_line(x,t,l),thick_line(x,t,r)),max(thick_line(x,l,o),thick_line(x,r,o)));
	float b=max(max(thick_line(x,l,lb),thick_line(x,r,rb)),max(thick_line(x,lb,ob),thick_line(x,rb,ob)));
	return max(max(a,b),thick_line(x,o,ob));
}

void fragment() {
	vec3 surface_color;
	if (traffic_front_cabin && UV.x < 0.25 && UV.y < 0.25) {
		// The front atlas cell occupies the first quarter in both axes.
		// Keep the original mesh UVs and use one filtered sample per pixel.
		surface_color = texture(front_cabin, UV * 4.0).rgb;
	} else if (cargo_live_role && UV.x >= 73.0/128.0 && UV.x <= 123.0/128.0 &&
			UV.y >= 69.0/128.0 && UV.y <= 91.0/128.0) {
		// Only the lower cab shell uses the hatch door tile. Keep the
		// front seam, and bring the aft seam flush with the short cab.
		float tile_u = (UV.x * 128.0 - 73.0) / 50.0;
		float old_u_at_pillar = (0.1797 + 0.88) / 1.713;
		float compressed = min(1.0, tile_u + max(0.0, tile_u - 0.25) *
			(0.875 - old_u_at_pillar) / (old_u_at_pillar - 0.25));
		surface_color = texture(albedo_atlas, vec2((73.0 + 50.0 * compressed) / 128.0, UV.y)).rgb;
	} else {
		surface_color = texture(albedo_atlas, UV).rgb;
	}
	// Thin printed defogger traces sit in the existing opaque glass.
	// At long distances only the original cabin sample survives.
	if (!cargo_live_role && cargo_original.w > 1.24 && cargo_original.w < 1.26) {
		vec2 pane = (UV * 128.0 - vec2(34.0, 2.0)) / 28.0;
		float rows = pane.y * 6.0 + 0.17;
		float aa = max(0.025, fwidth(rows));
		float trace = 1.0 - smoothstep(0.055, 0.055 + min(aa, 0.22), abs(fract(rows) - 0.5));
		float outer = 1.0 - smoothstep(0.40, 0.47, abs(pane.x - 0.5));
		float inset = smoothstep(0.11, 0.18, pane.y) * (1.0 - smoothstep(0.80, 0.89, pane.y));
		float readable = 1.0 - smoothstep(0.19, 0.39, aa);
		vec3 copper = OUTPUT_IS_SRGB ? vec3(0.48, 0.36, 0.25) : vec3(0.196, 0.107, 0.049);
		surface_color = mix(surface_color, copper, trace * outer * inset * readable * 0.56);
	}
	// The notchback rear seat ends in a shallow carpeted parcel shelf
	// behind the existing rear headrests. The lower edge is a cabin
	// shading cue only; glass silhouette, rear-view heater and geometry stay.
	if (!cargo_live_role && abs(1.375 - cargo_original.w) < 0.004) { // sedan parcel shelf
		vec2 pane = (UV * 128.0 - vec2(34.0, 2.0)) / 28.0;
		float across = abs(pane.x - 0.5);
		float side_fade = 1.0 - smoothstep(0.38, 0.49, across);
		float shelf_edge = 0.865 - 0.04 * across;
		float shelf = smoothstep(shelf_edge - 0.016, shelf_edge + 0.028, pane.y) * side_fade;
		float rim = (1.0 - smoothstep(0.015, 0.048, abs(pane.y - shelf_edge))) * side_fade;
		float readable = 1.0 - smoothstep(0.025, 0.095, fwidth(pane.y));
		vec3 textile = OUTPUT_IS_SRGB ? vec3(0.23, 0.25, 0.23) : vec3(0.043, 0.051, 0.043);
		vec3 binding = OUTPUT_IS_SRGB ? vec3(0.38, 0.39, 0.35) : vec3(0.119, 0.126, 0.100);
		surface_color = mix(surface_color, textile, shelf * readable * 0.75);
		surface_color = mix(surface_color, binding, rim * readable * 0.62);
	}
	// Five fine horizontal heater traces on the raked sedan backlight.
	// Fade them before they alias at ordinary traffic distance.
	if (!cargo_live_role && abs(cargo_original.w - 1.375) < 0.004) {
		vec2 pane = (UV * 128.0 - vec2(34.0, 2.0)) / 28.0;
		float rows = pane.y * 5.0 + 0.10;
		float aa = max(0.025, fwidth(rows));
		float trace = 1.0 - smoothstep(0.050, 0.050 + min(aa, 0.24), abs(fract(rows) - 0.5));
		float ends = 1.0 - smoothstep(0.39, 0.47, abs(pane.x - 0.5));
		float inset = smoothstep(0.10, 0.17, pane.y) * (1.0 - smoothstep(0.82, 0.94, pane.y));
		float readable = 1.0 - smoothstep(0.20, 0.42, aa);
		vec3 copper = OUTPUT_IS_SRGB ? vec3(0.47, 0.36, 0.27) : vec3(0.188, 0.107, 0.059);
		surface_color = mix(surface_color, copper, trace * ends * inset * readable * 0.66);
	}
	// The parked estate carries a low cargo shade inside the hatch.
	// Keep the same upper glass, reflections, material, and vehicle mesh.
	if (parked_estate_rear && UV.x > 0.25 && UV.x < 0.5 && UV.y < 0.25) {
		vec2 pane = (UV * 128.0 - vec2(34.0, 2.0)) / 28.0;
		float side_fade = 1.0 - smoothstep(0.39, 0.49, abs(pane.x - 0.5));
		float shelf_edge = 0.72 + 0.08 * pow(2.0 * (pane.x - 0.5), 2.0);
		float shelf = smoothstep(shelf_edge - 0.025, shelf_edge + 0.025, pane.y) * side_fade;
		float ridge = (1.0 - smoothstep(0.015, 0.046, abs(pane.y - shelf_edge))) * side_fade;
		vec3 textile = OUTPUT_IS_SRGB ? vec3(0.29, 0.29, 0.245) : vec3(0.068, 0.068, 0.049);
		vec3 binding = OUTPUT_IS_SRGB ? vec3(0.39, 0.38, 0.326) : vec3(0.126, 0.119, 0.087);
		surface_color = mix(surface_color, textile, 0.88 * shelf);
		surface_color = mix(surface_color, binding, 0.71 * ridge);
	}
	if (parked_estate_rear && cargo_original.w > 1.74 && cargo_original.w < 1.76) {
		vec2 pane = (UV * 128.0 - vec2(98.0, 2.0)) / 28.0;
		float edge = 0.715 + 0.035 * pow(2.0 * (pane.x - 0.5), 2.0);
		float shelf = smoothstep(edge - 0.055, edge + 0.06, pane.y);
		float ridge = 1.0 - smoothstep(0.020, 0.065, abs(pane.y - edge));
		vec3 textile = OUTPUT_IS_SRGB ? vec3(0.238, 0.243, 0.210) : vec3(0.046, 0.048, 0.036);
		vec3 binding = OUTPUT_IS_SRGB ? vec3(0.385, 0.376, 0.324) : vec3(0.123, 0.117, 0.086);
		surface_color = mix(surface_color, textile, 0.96 * shelf);
		surface_color = mix(surface_color, binding, 0.72 * ridge);
	}
	if (!cargo_live_role && abs(cargo_original.w - 1.50) < 0.004) {
		// Two pressed open slots and the rounded lip above each slot.
		// Antialias against pixel width so the ribs recede at street distance.
		float y = cargo_original.y;
		float end = 1.0 - smoothstep(0.155, 0.203, abs(cargo_original.x));
		float width = clamp(fwidth(y), 0.0015, 0.018);
		float hole = min(abs(y - 0.042), abs(y - 0.069));
		float recess = 1.0 - smoothstep(0.003, 0.007 + width, hole);
		float edge = 1.0 - smoothstep(0.0015, 0.004 + width, min(abs(y - 0.052), abs(y - 0.079)));
		surface_color *= 1.0 - 0.61 * end * recess;
		vec3 steel = OUTPUT_IS_SRGB ? vec3(0.15, 0.17, 0.14) : vec3(0.0196, 0.0245, 0.0174);
		surface_color += 0.57 * end * edge * steel;
	}
	ALBEDO = COLOR.rgb * surface_color;
	if (!cargo_live_role && abs(cargo_original.w - 1.125) < 0.003) {
		vec2 at = cargo_original.xy - vec2(0.0, -0.102);
		vec2 aa = clamp(fwidth(at), vec2(0.001), vec2(0.04, 0.016));
		vec2 d = abs(at);
		float pocket = (1.0 - smoothstep(0.172-aa.x, 0.172+aa.x,d.x)) *
			(1.0 - smoothstep(0.023-aa.y, 0.023+aa.y,d.y));
		float plate = (1.0 - smoothstep(0.145-aa.x, 0.145+aa.x,d.x)) *
			(1.0 - smoothstep(0.017-aa.y, 0.017+aa.y,d.y));
		float marks = (1.0 - smoothstep(0.092-aa.x, 0.092+aa.x,d.x)) *
			(1.0 - smoothstep(0.003,0.003+aa.y,d.y));
		vec3 base_plate = OUTPUT_IS_SRGB ? vec3(0.66,0.64,0.58) : vec3(0.393,0.367,0.296);
		ALBEDO = mix(ALBEDO * (1.0 - 0.36*pocket), base_plate * (1.0 - 0.53*marks), plate);
	}

	if (parked_estate_rear && cargo_original.w > 1.99) {
		// Weathered vertical ribs; at oblique or distant views the
		// antialiasing blends the fins down to black plastic.
		float slot = cargo_original.x / 0.075 + 0.5;
		float width = max(0.01, fwidth(slot));
		float ridge = 1.0 - smoothstep(0.085, 0.085 + width, abs(fract(slot) - 0.5));
		float detail = ridge * (1.0 - smoothstep(0.21, 0.53, width));
		ALBEDO *= 0.83 + 0.64 * detail;
	}
	if (sedan_roof_press.z > 0.5) {
		// Shade only the tagged sedan roof panel. The car still
		// casts the same silhouette and uses the same neutral atlas sample.
		vec2 panel = sedan_roof_press.xy - vec2(0.0, 0.08);
		vec2 breadth = abs(panel);
		vec2 shoulder = smoothstep(vec2(0.24, 0.29), vec2(0.61, 0.66), breadth);
		vec2 slope = sign(panel) * (vec2(0.07, 0.05) + vec2(0.20, 0.13) * shoulder)
			* smoothstep(vec2(0.0), vec2(0.24, 0.29), breadth);
		vec3 steel_normal = vec3(slope.x, 1.0, slope.y);
		mat2 roll = mat2(chassis_lean_basis, vec2(-chassis_lean_basis.y, chassis_lean_basis.x));
		mat2 pitch = mat2(chassis_pitch_basis, vec2(-chassis_pitch_basis.y, chassis_pitch_basis.x));
		steel_normal.xy = roll * steel_normal.xy;
		steel_normal.yz = pitch * steel_normal.yz;
		NORMAL = normalize(mat3(VIEW_MATRIX * MODEL_MATRIX) * steel_normal);
		ALBEDO *= mix(1.105, 0.860, max(shoulder.x, shoulder.y));
	}
	// Satin channels suggest pressed steel within the delivery cap's
	// original two painted triangles. Keep the unmodified cap edges,
	// model normals, mesh budget and baked fleet arrays.
	if (cargo_live_role && abs(cargo_original.y - 0.924) < 0.0005 &&
		abs(cargo_original.x) < 0.36 && cargo_original.z > -0.24 && cargo_original.z < 1.36) {
		vec2 cap = cargo_original.xz;
		float pixel_width = fwidth(cap.x);
		float aa = clamp(pixel_width, 0.002, 0.038);
		float channel = min(abs(cap.x), abs(abs(cap.x) - 0.278));
		float center = 1.0 - smoothstep(0.021, 0.021 + aa, channel);
		float rim = smoothstep(0.039 - aa, 0.045, channel) *
			(1.0 - smoothstep(0.045, 0.045 + aa, channel));
		float taper = smoothstep(-0.22, -0.08, cap.y) * (1.0 - smoothstep(1.19, 1.34, cap.y));
		float readable = 1.0 - smoothstep(0.18, 0.34, pixel_width);
		ALBEDO *= 1.0 + taper * readable * (0.100 * rim - 0.178 * center);
	}
	ROUGHNESS = mix(0.78, 0.53, painted_panel);
	// Low-cost diffuse clearcoat: a small grazing sheen, not a live reflection.
	vec3 n = normalize(NORMAL);
	vec3 eye = normalize(VIEW);
	float grazing = 1.0 - max(0.0, dot(n, eye));
	ALBEDO = mix(ALBEDO, ALBEDO * 1.22 + vec3(0.017, 0.023, 0.025),
		painted_panel * smoothstep(0.21, 0.78, grazing));
	// Only the four cabin panes sample the first atlas row. Let their
	// highlights respond to the angle of the fixed sky instead of baking
	// more permanent glare over the original seats and driver silhouettes.
	if (UV.y < 0.25) {
		vec3 sky_ray = mat3(INV_VIEW_MATRIX) * reflect(-eye, n);
		float sky = smoothstep(0.06, 0.64, sky_ray.y);
		float weight = sky * (0.10 + 0.20 * grazing);
		vec3 tint = OUTPUT_IS_SRGB ? vec3(0.55, 0.60, 0.56) : vec3(0.265, 0.318, 0.274);
		ALBEDO = mix(ALBEDO, tint, weight);
	}
	// A fixed triangular vent window beside the delivery cab's drop glass.
	// Restrict the divider to the mirrored side-door glass tile. It adds
	// no surface and leaves the original aperture and driver silhouette.
	if (cargo_live_role && abs(cargo_original.w) > 0.98 &&
			UV.x >= 66.0 / 128.0 && UV.x <= 94.0 / 128.0 &&
			UV.y >= 2.0 / 128.0 && UV.y <= 30.0 / 128.0) {
		vec2 pane = (UV * 128.0 - vec2(66.0, 2.0)) / 28.0;
		float from_front = cargo_original.x > 0.0 ? pane.x : 1.0 - pane.x;
		float seam = from_front - mix(0.21, 0.29, pane.y);
		float footprint = fwidth(seam);
		float aa = clamp(footprint, 0.001, 0.10);
		float gasket = (1.0 - smoothstep(0.019, 0.019 + aa, abs(seam))) *
			(1.0 - smoothstep(0.08, 0.17, footprint));
		float edge = (1.0 - smoothstep(0.002, 0.008 + aa, abs(seam + 0.013))) *
			(1.0 - smoothstep(0.02, 0.06, aa));
		vec3 frame = OUTPUT_IS_SRGB ? vec3(0.17, 0.18, 0.16) : vec3(0.025, 0.027, 0.022);
		ALBEDO = mix(ALBEDO, frame * (1.0 + 0.55 * edge), gasket * 0.84);
		ROUGHNESS = mix(ROUGHNESS, 0.81, gasket);
	}
	// No extra light, material, blend pass, or geometry.
	vec3 warm_lens = OUTPUT_IS_SRGB ? vec3(0.43, 0.060, 0.035) : vec3(0.43, 0.021, 0.012);
	EMISSION = warm_lens * brake_level * (1.0 - COLOR.a)
		+ survey_lens_light.rgb * survey_lens_energy;
	if (delivery_lens_side * delivery_turn > 0.75) {
		EMISSION += OUTPUT_IS_SRGB ? vec3(0.84, 0.32, 0.042) : vec3(0.74, 0.17, 0.009);
	}
	// Authored 1980s/90s freight mark painted only on this opaque side stamping.
	// The mark needs no transforms, simulation state or extra material draw.
	if (cargo_live_role && abs(cargo_original.w)>0.98 && abs(cargo_original.x)>0.62 &&
		abs(UV.x-0.75)<0.001 && abs(UV.y-0.75)<0.001) {
		vec2 p = vec2(cargo_original.z-0.91, cargo_original.y-0.594) / 0.26;
		float panel = box_ink(p,vec2(0.0),vec2(1.93,0.45));
		if(panel>0.0) {
			float parcel = freight_icon(p-vec2(-1.26,0.012));
			float dash_long = box_ink(p,vec2(0.40,0.15),vec2(0.80,0.09));
			float dash_short = box_ink(p,vec2(0.13,-0.15),vec2(0.53,0.071));
			// Make the courier's original crate readable even when the
			// lower body falls into shade. The border is the old petrol
			// paint; the inner enamel is a warm, slightly aged ivory.
			vec3 ink=OUTPUT_IS_SRGB ? vec3(0.205,0.290,0.299) : vec3(0.034,0.069,0.073);
			vec3 enamel=OUTPUT_IS_SRGB ? vec3(0.76,0.735,0.632) : vec3(0.538,0.499,0.357);
			vec3 line=OUTPUT_IS_SRGB ? vec3(0.55,0.313,0.198) : vec3(0.265,0.080,0.033);
			float face=box_ink(p,vec2(0.0),vec2(1.81,0.36));
			float restrained_stripe=box_ink(p,vec2(0.18,-0.278),vec2(1.46,0.038));
			float sign_body=box_ink(p,vec2(0.53,0.0),vec2(1.28,0.36));
			vec3 mark=mix(ink,enamel,face * sign_body);
			mark=mix(mark,line,restrained_stripe * face);
			mark=mix(mark,ink,max(dash_long,dash_short));
			mark=mix(mark,enamel,parcel);
			ALBEDO=mix(ALBEDO,mark,0.94*panel);
		}
	}

}
