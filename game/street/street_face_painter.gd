extends RefCounted
## Original procedural fallback, loaded only when the exact baked face bank
## cannot supply a requested key. The authored formulas are unchanged.
const Face = preload("res://street/street_face.gd")
const SEGMENTS := Face.SEGMENTS
const OLDER_RESIDENT := Face.OLDER_RESIDENT
const NECK_RIM := Face.NECK_RIM
const JAW_ABOVE_RIM := Face.JAW_ABOVE_RIM


static func _painted_shell(jaw: float, nose: float, character: int, complexion: Color,
		dock_jaw_pigment := true, commuter_midface := true, older_brow := true, surveyor_midface := true, track_midface := true, quilt_midface := true, older_bridge := true, surveyor_jaw := true, older_lower_face := true, dock_midface := true, quilt_lower_face := true, track_lower_face := true, commuter_lower_face := true) -> Array:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var samples := _surface_samples(jaw, nose, character, complexion, dock_jaw_pigment, commuter_midface, older_brow, surveyor_midface, track_midface, quilt_midface, older_bridge, surveyor_jaw, older_lower_face, dock_midface, quilt_lower_face, track_lower_face, commuter_lower_face)
	var points: PackedVector3Array = samples.points
	var normals: PackedVector3Array = samples.normals
	var pigments: PackedColorArray = samples.pigments
	for row in int(samples.rows) - 1:
		for step in SEGMENTS:
			var next := (step + 1) % SEGMENTS
			var lower := row * SEGMENTS
			var upper := lower + SEGMENTS
			for idx: int in [lower + step, lower + next, upper + next,
					lower + step, upper + next, upper + step]:
				builder.set_normal(normals[idx])
				builder.set_color(pigments[idx])
				builder.add_vertex(points[idx])
	# Leave the lower edge open: the skinned neck uses the same rim.
	var crown: PackedVector3Array = samples.crown
	for step in SEGMENTS:
		for p: Vector3 in [samples.center, crown[step], crown[(step + 1) % SEGMENTS]]:
			builder.set_normal(Vector3.UP)
			builder.set_color(complexion)
			builder.add_vertex(p)
	builder.index()
	return builder.commit_to_arrays()


static func _surface_samples(jaw: float, nose: float, character: int, complexion: Color,
		dock_jaw_pigment := true, commuter_midface := true, older_brow := true, surveyor_midface := true, track_midface := true, quilt_midface := true, older_bridge := true, surveyor_jaw := true, older_lower_face := true, dock_midface := true, quilt_lower_face := true, track_lower_face := true, commuter_lower_face := true) -> Dictionary:
	var rings: Array[Vector4] = [
		Vector4(NECK_RIM.x, NECK_RIM.y * jaw, NECK_RIM.z, NECK_RIM.w),
		Vector4(JAW_ABOVE_RIM.x, JAW_ABOVE_RIM.y * jaw, JAW_ABOVE_RIM.z, JAW_ABOVE_RIM.w),
		Vector4(0.003, 0.061 * jaw, 0.068, -0.021),
		Vector4(0.022, 0.067 * lerpf(1.0, jaw, 0.50), 0.074, -0.018),
		Vector4(0.042, 0.073 * lerpf(1.0, jaw, 0.21), 0.079, -0.015),
		Vector4(0.058, 0.076, 0.081, -0.012), Vector4(0.072, 0.077, 0.081, -0.008),
		Vector4(0.086, 0.078, 0.082, -0.006), Vector4(0.104, 0.078, 0.083, -0.002),
		Vector4(0.119, 0.078, 0.083, 0.000), Vector4(0.148, 0.076, 0.081, 0.005),
		Vector4(0.165, 0.072, 0.078, 0.007), Vector4(0.204, 0.039, 0.050, 0.011),
		Vector4(0.215, 0.004, 0.007, 0.016)]
	# Adjacent triangles reuse the same analytic point, tangent and pigment.
	# Compute each ring sample once, but keep the original corner order so
	# projection rays, welded normals and the neck contract are unchanged.
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var pigments := PackedColorArray()
	var sample_count := rings.size() * SEGMENTS
	points.resize(sample_count)
	normals.resize(sample_count)
	pigments.resize(sample_count)
	# Normals reference the exact neighboring ring positions that are
	# already used to build faces, so sample the whole grid first.
	for row in rings.size():
		for step in SEGMENTS:
			points[row * SEGMENTS + step] = _point(rings[row], TAU * step / SEGMENTS, nose, character, older_bridge)
	for row in rings.size():
		var next := mini(row + 1, rings.size() - 1) * SEGMENTS
		var prev := maxi(row - 1, 0) * SEGMENTS
		for step in SEGMENTS:
			var idx := row * SEGMENTS + step
			var angle := TAU * step / SEGMENTS
			var p := points[idx]
			var tangent := _point(rings[row], angle + 0.002, nose, character, older_bridge) - _point(rings[row], angle - 0.002, nose, character, older_bridge)
			var across := points[next + step] - points[prev + step]
			if row == 0:
				# Continue the jaw slope into the throat.
				var below := Vector3(p.x * 0.95, p.y - 0.020, lerpf(0.002, p.z, 0.74))
				across = across.normalized() + (p - below).normalized()
			normals[idx] = across.cross(tangent).normalized()
			pigments[idx] = _complexion(p, angle, character, complexion, dock_jaw_pigment, commuter_midface, older_brow, surveyor_midface, track_midface, quilt_midface, surveyor_jaw, older_lower_face, dock_midface, quilt_lower_face, track_lower_face, commuter_lower_face)
	var cap := points.slice(sample_count - SEGMENTS)
	var crown := rings[-1]
	return {"rows": rings.size(), "points": points, "normals": normals, "pigments": pigments,
		"crown": cap, "center": Vector3(0.0, crown.x, crown.w)}


static func _complexion(p: Vector3, angle: float, character: int, base: Color,
		dock_jaw_pigment := true, commuter_midface := true, older_brow := true, surveyor_midface := true, track_midface := true, quilt_midface := true, surveyor_jaw := true, older_lower_face := true, dock_midface := true, quilt_lower_face := true, track_lower_face := true, commuter_lower_face := true) -> Color:
	# Small amounts of original diffuse pigment. Blend down to the exact neck
	# swatch at the open rim, so movement cannot reveal a colored jaw seam.
	var front := smoothstep(0.18, 0.82, -sin(angle)) * smoothstep(-0.010, 0.036, p.y)
	if front <= 0.0:
		return base
	var cheek_x: float = [0.045, 0.049, 0.043, 0.052, 0.046, 0.046][character]
	var warmth: float = [0.09, 0.07, 0.08, 0.11, 0.07, 0.10][character]
	var cheek := front * _soft_peak(absf(p.x), cheek_x, 0.019) * _soft_peak(p.y, 0.054, 0.023)
	var nose := front * _soft_peak(p.x, 0.0, 0.017) * _soft_peak(p.y, 0.072, 0.025)
	var socket := front * _soft_peak(absf(p.x), 0.037, 0.017) * _soft_peak(p.y, 0.089, 0.012)
	# Relative to each character's own complexion, not one shared blush color.
	var warm := Color(clampf(base.r + 0.16, 0.0, 1.0), base.g * 0.89, base.b * 0.91, base.a)
	var age_shade := 0.0
	if character == OLDER_RESIDENT:
		# Broad under-eye and smile-fold pigment, not dark wire-like lines.
		var lower_lid := _soft_peak(absf(p.x), 0.046, 0.023) * _soft_peak(p.y, 0.075, 0.007)
		var fold_x := lerpf(0.038, 0.022, smoothstep(0.024, 0.054, p.y))
		var smile_fold := _soft_peak(absf(p.x), fold_x, 0.010) * _soft_peak(p.y, 0.029, 0.012)
		age_shade = front * (lower_lid * 0.071 + smile_fold * 0.064)
	var skin_tone := base.lerp(warm, cheek * warmth * 2.0).lightened(nose * 0.058).darkened(socket * 0.066 + age_shade)
	if dock_jaw_pigment and character == 3 and p.y > 0.0 and p.y < 0.059 and p.z < 0.0 \
			and (p.y < 0.0419 or absf(p.x) < 0.027 or absf(p.x) > 0.062):
		# Muted cool pigment across the same dockworker's chin and lower jaw.
		# Keep the neck swatch and lip motion; no extra layer or silhouette.
		var chin := _soft_peak(absf(p.x), 0.022, 0.041) * _soft_peak(p.y, 0.023, 0.025)
		var lower_cheek := _soft_peak(absf(p.x), 0.047, 0.021) * _soft_peak(p.y, 0.040, 0.019)
		var cool := Color(base.r * 0.82, base.g * 0.91, base.b * 0.96, base.a)
		var pigment := clampf(front * (chin * 0.67 + lower_cheek * 0.28), 0.0, 0.68)
		if pigment > 0.0:
			skin_tone = skin_tone.lerp(cool, pigment)
	if dock_midface and character == 3 and p.y > 0.059 and p.y < 0.120 and p.z < -0.040 and absf(p.x) < 0.065:
		# The dock worker has a broad cheekbone and strong brow. Keep the
		# existing cool jaw tint and lip geometry, add diffuse daylight
		# over the bridge and soft shadow around the upper nasal wings.
		var wing := _soft_peak(absf(p.x), 0.022, 0.017) * _soft_peak(p.y, 0.073, 0.021)
		var orbit := _soft_peak(absf(p.x), 0.046, 0.021) * _soft_peak(p.y, 0.085, 0.017)
		var ridge := _soft_peak(p.x, 0.0, 0.022) * _soft_peak(p.y, 0.088, 0.031)
		var reflected := Color(clampf(base.r+0.14,0.0,1.0),clampf(base.g+0.09,0.0,1.0),clampf(base.b+0.045,0.0,1.0),base.a)
		skin_tone = skin_tone.darkened(front*(wing*0.18+orbit*0.16)).lerp(reflected,front*ridge*0.45)
		var offset := Vector3(skin_tone.r-base.r,skin_tone.g-base.g,skin_tone.b-base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone,0.079/offset.length())
	if commuter_midface and character == 2 and p.y > 0.041 and p.y < 0.105 and p.z < 0.0 \
			and absf(p.x) < 0.057:
		# A little warmer reflected pigment across the bridge and a muted
		# shade at the sides of the nose. Keep the fitted eye/lip geometry,
		# neck swatch and scalp unchanged; this is the existing face mesh.
		var wing := _soft_peak(absf(p.x), 0.020, 0.016) * _soft_peak(p.y, 0.058, 0.016)
		var under_eye := _soft_peak(absf(p.x), 0.041, 0.017) * _soft_peak(p.y, 0.068, 0.013)
		var ridge := _soft_peak(p.x, 0.0, 0.018) * _soft_peak(p.y, 0.077, 0.022)
		# Leave the existing warm cheek blush intact. New tone belongs
		# on the bridge and sockets, not across the cheekbone.
		if p.y >= 0.042 and p.y <= 0.061 and absf(p.x) >= 0.030:
			return skin_tone
		var shade := front * (wing * 0.15 + under_eye * 0.085)
		var warm_bridge := Color(clampf(base.r + 0.15, 0.0, 1.0), clampf(base.g + 0.075, 0.0, 1.0), base.b * 1.035, base.a)
		skin_tone = skin_tone.darkened(shade).lerp(warm_bridge, front * ridge * 0.24)
		# Keep the combined pigment within the existing complexion limit,
		# leaving a margin for the mesh's quantized vertex colors.
		var offset := Vector3(skin_tone.r - base.r, skin_tone.g - base.g, skin_tone.b - base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone, 0.079 / offset.length())
	if older_brow and character == OLDER_RESIDENT and p.y > 0.085 and p.y < 0.149 and p.z < -0.04 \
			and absf(p.x) < 0.067:
		# A broad recessed orbital / temple pigment, not lines painted
		# across the forehead. Preserve the gaze attachments and hairline.
		var brow := _soft_peak(absf(p.x), 0.037, 0.027) * _soft_peak(p.y, 0.105, 0.018)
		var temple := _soft_peak(absf(p.x), 0.057, 0.018) * _soft_peak(p.y, 0.124, 0.022)
		var center := _soft_peak(p.x, 0.0, 0.026) * _soft_peak(p.y, 0.130, 0.023)
		var daylight := Color(clampf(base.r + 0.11, 0.0, 1.0),clampf(base.g + 0.075,0.0,1.0),clampf(base.b + 0.04,0.0,1.0),base.a)
		skin_tone = skin_tone.darkened(front * (brow * 0.19 + temple * 0.18)).lerp(daylight, front * center * 0.65)
		# Respect the inherited complexion bound after vertex-color quantization.
		var offset := Vector3(skin_tone.r - base.r, skin_tone.g - base.g, skin_tone.b - base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone, 0.079 / offset.length())
	if surveyor_midface and character == 0 and p.y > 0.039 and p.y < 0.106 and p.z < -0.048 and absf(p.x) < 0.057:
		# Field surveyor: light over the bridge, soft shade at the wings
		# and below the eyes. Keep the inherited warm cheek patches.
		if p.y >= 0.042 and p.y <= 0.061 and absf(p.x) >= 0.030:
			return skin_tone
		var wing := _soft_peak(absf(p.x), 0.020, 0.016) * _soft_peak(p.y, 0.060, 0.020)
		var lower_lid := _soft_peak(absf(p.x), 0.042, 0.018) * _soft_peak(p.y, 0.075, 0.014)
		var ridge := _soft_peak(p.x, 0.0, 0.020) * _soft_peak(p.y, 0.077, 0.026)
		var reflected := Color(clampf(base.r + 0.12, 0.0, 1.0),clampf(base.g + 0.085,0.0,1.0),clampf(base.b + 0.035,0.0,1.0),base.a)
		skin_tone = skin_tone.darkened(front*(wing*0.14+lower_lid*0.09)).lerp(reflected,front*ridge*0.26)
		var offset := Vector3(skin_tone.r-base.r,skin_tone.g-base.g,skin_tone.b-base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone,0.079/offset.length())
	if track_midface and character == 4 and p.y > 0.041 and p.y < 0.106 and p.z < -0.043 and absf(p.x) < 0.058:
		# A muted reflected ridge and soft orbital/nose-wing shade on the
		# track-jacket resident's own complexion. Keep the cheek blush,
		# fitted eyelids, lip shape and silhouette exactly as before.
		if p.y >= 0.042 and p.y <= 0.061 and absf(p.x) >= 0.030:
			return skin_tone
		var wing := _soft_peak(absf(p.x), 0.019, 0.018) * _soft_peak(p.y, 0.058, 0.018)
		var socket_edge := _soft_peak(absf(p.x), 0.042, 0.020) * _soft_peak(p.y, 0.074, 0.016)
		var ridge := _soft_peak(p.x, 0.0, 0.019) * _soft_peak(p.y, 0.079, 0.028)
		var bounce := Color(clampf(base.r + 0.13, 0.0, 1.0), clampf(base.g + 0.075, 0.0, 1.0), clampf(base.b + 0.035, 0.0, 1.0), base.a)
		skin_tone = skin_tone.darkened(front * (wing * 0.18 + socket_edge * 0.105)).lerp(bounce, front * ridge * 0.39)
		var offset := Vector3(skin_tone.r - base.r, skin_tone.g - base.g, skin_tone.b - base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone, 0.079 / offset.length())
	if quilt_midface and character == 5 and p.y > 0.041 and p.y < 0.106 and p.z < -0.044 and absf(p.x) < 0.058:
		# Original quilted resident: a soft warm cheek and bridge, with
		# subdued lower-orbit and nose-wing shade. No changes to the skin
		# seam, fitted facial details, hairline or any other resident.
		var cheek_bounce := _soft_peak(absf(p.x), 0.038, 0.021) * _soft_peak(p.y, 0.057, 0.017)
		var wing := _soft_peak(absf(p.x), 0.020, 0.015) * _soft_peak(p.y, 0.060, 0.019)
		var orbit := _soft_peak(absf(p.x), 0.041, 0.019) * _soft_peak(p.y, 0.080, 0.015)
		var ridge := _soft_peak(p.x, 0.0, 0.020) * _soft_peak(p.y, 0.079, 0.025)
		var rosy := Color(clampf(base.r + 0.11, 0.0, 1.0), base.g * 0.87, base.b * 0.92, base.a)
		var reflected := Color(clampf(base.r + 0.13, 0.0, 1.0), clampf(base.g + 0.09, 0.0, 1.0), clampf(base.b + 0.04, 0.0, 1.0), base.a)
		skin_tone = skin_tone.darkened(front * (wing * 0.16 + orbit * 0.13)).lerp(rosy, front * cheek_bounce * 0.36).lerp(reflected, front * ridge * 0.32)
		var offset := Vector3(skin_tone.r-base.r,skin_tone.g-base.g,skin_tone.b-base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone, 0.079 / offset.length())
	if surveyor_jaw and character == 0 and p.y > 0.0 and p.y < 0.039 and p.z < -0.044:
		# Soft cool jaw shadow on the field surveyor's lower face, leaving
		# his existing lip shape, midface, skin rim and neck join intact.
		var chin := _soft_peak(absf(p.x), 0.017, 0.041) * _soft_peak(p.y, 0.024, 0.026)
		var jawline := _soft_peak(absf(p.x), 0.049, 0.022) * _soft_peak(p.y, 0.027, 0.022)
		var cool := Color(base.r * 0.74, base.g * 0.88, base.b * 0.94, base.a)
		var pigment := clampf(front * (chin * 0.76 + jawline * 0.46), 0.0, 0.72)
		skin_tone = skin_tone.lerp(cool, pigment)
		var offset := Vector3(skin_tone.r - base.r, skin_tone.g - base.g, skin_tone.b - base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone, 0.079 / offset.length())
	if older_lower_face and character == OLDER_RESIDENT and p.y > 0.013 and p.y < 0.075 and p.z < -0.039 and absf(p.x) > 0.018 and absf(p.x) < 0.069:
		# Preserve the inherited warm cheekbone; the mature fold belongs
		# below/beside it, not across the preexisting blush.
		if p.y >= 0.042 and p.y <= 0.061 and absf(p.x) >= 0.030:
			return skin_tone
		# Mature cheek volume: soft fold from the nasal wing toward the
		# smile corner, with a little warm bounce outside it. No painted
		# hard wrinkle, changed lip motion, neck seam or altered shape.
		var fold_x := lerpf(0.042,0.028,smoothstep(0.018,0.071,p.y))
		var fold := _soft_peak(absf(p.x),fold_x,0.017) * _soft_peak(p.y,0.043,0.027)
		var mature_cheek := _soft_peak(absf(p.x),0.055,0.018) * _soft_peak(p.y,0.053,0.022)
		var warm_reflect := Color(clampf(base.r+0.08,0.0,1.0),clampf(base.g+0.052,0.0,1.0),clampf(base.b+0.025,0.0,1.0),base.a)
		skin_tone = skin_tone.darkened(front*fold*0.21).lerp(warm_reflect,front*mature_cheek*0.35)
		var offset := Vector3(skin_tone.r-base.r,skin_tone.g-base.g,skin_tone.b-base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone,0.079/offset.length())
	if quilt_lower_face and character == 5 and p.y > 0.0 and p.y < 0.041 and p.z < -0.039:
		# The lower lip turns into a soft chin plane. Keep the existing
		# blush, eye sockets, lip ribbons, neck rim, and all other heads.
		var hollow := _soft_peak(absf(p.x),0.020,0.030) * _soft_peak(p.y,0.018,0.022)
		var jawline := _soft_peak(absf(p.x),0.049,0.022) * _soft_peak(p.y,0.022,0.020)
		var chin := _soft_peak(p.x,0.0,0.025) * _soft_peak(p.y,0.033,0.020)
		var cool := Color(base.r*0.81,base.g*0.88,base.b*0.95,base.a)
		var reflected := Color(clampf(base.r+0.10,0.0,1.0),clampf(base.g+0.075,0.0,1.0),clampf(base.b+0.04,0.0,1.0),base.a)
		skin_tone = skin_tone.lerp(cool,front*(hollow*0.75+jawline*0.46)).lerp(reflected,front*chin*0.30)
		var offset := Vector3(skin_tone.r-base.r,skin_tone.g-base.g,skin_tone.b-base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone,0.079/offset.length())
	if track_lower_face and character == 4 and p.y > 0.0 and p.y < 0.041 and p.z < -0.039:
		# A narrower, youthful jaw plane with soft reflected chin light.
		# Preserve the original lip, neck join, midface and silhouette.
		var hollow := _soft_peak(absf(p.x),0.024,0.036) * _soft_peak(p.y,0.019,0.021)
		var jawline := _soft_peak(absf(p.x),0.046,0.025) * _soft_peak(p.y,0.026,0.020)
		var chin := _soft_peak(p.x,0.0,0.027) * _soft_peak(p.y,0.034,0.018)
		var shadow := Color(base.r*0.76,base.g*0.89,base.b*0.97,base.a)
		var bounce := Color(clampf(base.r+0.12,0.0,1.0),clampf(base.g+0.082,0.0,1.0),clampf(base.b+0.045,0.0,1.0),base.a)
		skin_tone = skin_tone.lerp(shadow,front*(hollow*0.76+jawline*0.52)).lerp(bounce,front*chin*0.39)
		var offset := Vector3(skin_tone.r-base.r,skin_tone.g-base.g,skin_tone.b-base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone,0.079/offset.length())
	if commuter_lower_face and character == 2 and p.y > 0.0 and p.y < 0.041 and p.z < -0.039:
		# The commuter's rounded chin catches reflected daylight below
		# the lower lip; muted warm jaw plane preserves her complexion.
		var hollow := _soft_peak(absf(p.x),0.019,0.030) * _soft_peak(p.y,0.019,0.023)
		var jawline := _soft_peak(absf(p.x),0.046,0.021) * _soft_peak(p.y,0.023,0.020)
		var chin := _soft_peak(p.x,0.0,0.027) * _soft_peak(p.y,0.034,0.018)
		var shadow := Color(base.r*0.75,base.g*0.88,base.b*0.95,base.a)
		var daylight := Color(clampf(base.r+0.12,0.0,1.0),clampf(base.g+0.079,0.0,1.0),clampf(base.b+0.051,0.0,1.0),base.a)
		skin_tone = skin_tone.lerp(shadow,front*(hollow*0.74+jawline*0.49)).lerp(daylight,front*chin*0.44)
		var offset := Vector3(skin_tone.r-base.r,skin_tone.g-base.g,skin_tone.b-base.b)
		if offset.length() > 0.079:
			skin_tone = base.lerp(skin_tone,0.079/offset.length())
	return skin_tone


static func _point(ring: Vector4, angle: float, nose: float, character: int, older_bridge := true) -> Vector3:
	var p := Vector3(ring.y * cos(angle), ring.x, ring.w + ring.z * sin(angle))
	if is_equal_approx(ring.x, NECK_RIM.x):
		# Raise the sides and nape without moving the point under the chin.
		var behind := maxf(0.0, sin(angle))
		var front := maxf(0.0, -sin(angle))
		p.y += 0.012 * (1.0 - front)
		# The chin is shaped by the ring above. Tuck its attachment
		# back under that chin so the throat does not stretch into it.
		p.z += 0.023 * front * front + 0.010 * behind
	var front := smoothstep(0.30, 0.93, -sin(angle))
	if front <= 0.0:
		return p
	var cheek_breadth: float = [0.046, 0.048, 0.044, 0.052, 0.045, 0.047][character]
	var cheek_strength: float = [0.0065, 0.0045, 0.006, 0.008, 0.005, 0.0075][character]
	var cheek := cheek_strength * _soft_peak(absf(p.x), cheek_breadth, 0.017) * _soft_peak(p.y, 0.060, 0.024)
	var eyebrow := 0.0035 * _soft_peak(absf(p.x), 0.041, 0.024) * _soft_peak(p.y, 0.107, 0.016)
	var eye_socket := 0.0030 * _soft_peak(absf(p.x), 0.038, 0.018) * _soft_peak(p.y, 0.086, 0.011)
	var bridge_width := lerpf(0.017, 0.011, smoothstep(0.061, 0.107, p.y))
	var nose_tip := 0.022 * nose * smoothstep(0.041, 0.057, p.y) * (1.0 - smoothstep(0.058, 0.119, p.y))
	var nose_ridge := nose_tip * _soft_peak(p.x, 0.0, bridge_width)
	if character == OLDER_RESIDENT and older_bridge:
		# Give the older face a rounded nasal tip and wings. Taper
		# in before the lower orbit; neither jaw nor mouth moves.
		var vertical := smoothstep(0.049, 0.058, p.y) * (1.0 - smoothstep(0.071, 0.085, p.y))
		var spread := lerpf(0.035, 0.017, smoothstep(0.058, 0.074, p.y))
		var center := 1.0 - smoothstep(0.005, spread, absf(p.x))
		nose_ridge += 0.0055 * vertical * center
	var lips := 0.0033 * _soft_peak(p.x, 0.0, 0.023) * _soft_peak(p.y, 0.023, 0.012)
	var lower_cheek := 0.0
	if character == OLDER_RESIDENT:
		lower_cheek = 0.0044 * _soft_peak(absf(p.x), 0.051, 0.019) * _soft_peak(p.y, 0.025, 0.019)
	p.z -= front * (cheek + eyebrow + nose_ridge + lips + lower_cheek - eye_socket)
	return p


static func _soft_peak(at: float, center: float, radius: float) -> float:
	var t := (at - center) / radius
	return exp(-t * t)
