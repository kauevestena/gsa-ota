extends RefCounted

const HeadDetailBank = preload("res://street/street_head_detail_bank.gd")
## Original continuous face surface. Base coordinates are head-local metres;
## nose, cheeks and brow are shaped into the same shell, not stacked pieces.

const SEGMENTS := 24
const OLDER_RESIDENT := 1
const NECK_RIM := Vector4(-0.033, 0.040, 0.053, -0.026)
const JAW_ABOVE_RIM := Vector4(-0.016, 0.049, 0.060, -0.024)
# Cache only the original computation, not rendering resources. Every
# head still emits its own mesh with the same construction order.
const FACE_SAMPLE_LIMIT := 8
static var _samples: Array[Dictionary] = []

# The six stock heads are baked from _painted_shell by tools/generate_face_shells.gd.
# Bind the decoder to the exact generated asset, not arbitrary serialized input.
const FACE_BANK_VERSION := "GSA_FACE_SHELL_BANK_V1"
const FACE_BANK_PATH := "res://street/face_shells.zst"
const FACE_BANK_RAW_SIZE := 134112
const FACE_BANK_PACKED_SIZE := 22767
const FACE_BANK_SHA256 := "d7282b0e8d9562796d433c3fd3f7b573d8ddac15b10840b3613fb0b26f9eec18"
static var _bank_checked := false
static var _bank: Array = []


# Every sector contributes six indices; the initial strip starts at the
# neck opening. Export the exact stored positions and normals for skinning.
static func neck_rim(mesh_surface: Mesh) -> Array[PackedVector3Array]:
	var arrays := mesh_surface.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var positions := PackedVector3Array()
	var directions := PackedVector3Array()
	for i in SEGMENTS:
		positions.append(vertices[indices[6 * i]])
		directions.append(normals[indices[6 * i]])
	return [positions, directions]


static func mesh(jaw: float, nose: float, character: int, complexion: Color) -> ArrayMesh:
	return _mesh_from_samples(_sample_entry(jaw, nose, character, complexion).arrays)


static func mesh_and_probe_triangles(jaw: float, nose: float, character: int, complexion: Color) -> Array:
	var sample := _sample_entry(jaw, nose, character, complexion)
	var surface := _mesh_from_samples(sample.arrays)
	# The fitted attachments all consume the same padded, indexed face.
	# Retain only its exact triangle stream, not the scene's render mesh.
	if not sample.has("triangles"):
		sample.triangles = surface.get_faces()
	return [surface, sample.triangles.duplicate()]


static func _sample_entry(jaw: float, nose: float, character: int, complexion: Color) -> Dictionary:
	for entry in _samples:
		if entry.jaw == jaw and entry.nose == nose and entry.character == character and entry.complexion == complexion:
			return entry
	var arrays := _authored_face(jaw, nose, character, complexion)
	if arrays.is_empty():
		arrays = _painted_shell(jaw, nose, character, complexion)
	if _samples.size() >= FACE_SAMPLE_LIMIT:
		_samples.pop_front()
	var entry := {"jaw": jaw, "nose": nose, "character": character, "complexion": complexion, "arrays": arrays}
	_samples.append(entry)
	return entry


static func _read_face_bank(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != FACE_BANK_PACKED_SIZE:
		return []
	var data := file.get_buffer(FACE_BANK_PACKED_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(data)
	if digest.finish().hex_encode() != FACE_BANK_SHA256:
		return []
	var raw := data.decompress(FACE_BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != FACE_BANK_RAW_SIZE:
		return []
	var packet: Variant = bytes_to_var(raw) # Data only; no object deserialization.
	if not (packet is Array and packet.size() == 2 and packet[0] == FACE_BANK_VERSION
			and packet[1] is Array and packet[1].size() == 6):
		return []
	for i in packet[1].size():
		var row: Variant = packet[1][i]
		if not (row is Array and row.size() == 5 and row[0] is float and row[1] is float
				and row[2] is int and row[2] == i and row[3] is Color and row[4] is Array
				and row[4].size() == Mesh.ARRAY_MAX):
			return []
		var arrays: Array = row[4]
		if not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array
				and arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array
				and arrays[Mesh.ARRAY_COLOR] is PackedColorArray
				and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array):
			return []
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		if (count == 0 or arrays[Mesh.ARRAY_NORMAL].size() != count
				or arrays[Mesh.ARRAY_COLOR].size() != count
				or arrays[Mesh.ARRAY_INDEX].size() != SEGMENTS * (13 * 6 + 3)):
			return []
	return packet[1]


static func _authored_face(jaw: float, nose: float, character: int, complexion: Color) -> Array:
	if not _bank_checked:
		_bank_checked = true
		_bank = _read_face_bank(FACE_BANK_PATH)
	for i in _bank.size():
		var row: Array = _bank[i]
		if row[0] == jaw and row[1] == nose and row[2] == character and row[3] == complexion:
			var arrays: Array = row[4]
			# Once consumed, keep only the existing bounded procedural cache.
			_bank.remove_at(i)
			return arrays
	return []


static func _mesh_from_samples(arrays: Array) -> ArrayMesh:
	var resource := ArrayMesh.new()
	resource.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return resource


static func _painted_shell(jaw: float, nose: float, character: int, complexion: Color,
		dock_jaw_pigment := true, commuter_midface := true, older_brow := true, surveyor_midface := true, track_midface := true, quilt_midface := true, older_bridge := true, surveyor_jaw := true, older_lower_face := true, dock_midface := true, quilt_lower_face := true) -> Array:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	var samples := _surface_samples(jaw, nose, character, complexion, dock_jaw_pigment, commuter_midface, older_brow, surveyor_midface, track_midface, quilt_midface, older_bridge, surveyor_jaw, older_lower_face, dock_midface, quilt_lower_face)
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
		dock_jaw_pigment := true, commuter_midface := true, older_brow := true, surveyor_midface := true, track_midface := true, quilt_midface := true, older_bridge := true, surveyor_jaw := true, older_lower_face := true, dock_midface := true, quilt_lower_face := true) -> Dictionary:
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
			pigments[idx] = _complexion(p, angle, character, complexion, dock_jaw_pigment, commuter_midface, older_brow, surveyor_midface, track_midface, quilt_midface, surveyor_jaw, older_lower_face, dock_midface, quilt_lower_face)
	var cap := points.slice(sample_count - SEGMENTS)
	var crown := rings[-1]
	return {"rows": rings.size(), "points": points, "normals": normals, "pigments": pigments,
		"crown": cap, "center": Vector3(0.0, crown.x, crown.w)}


static func horizontal_bands(triangles: PackedVector3Array) -> Dictionary[int, PackedVector3Array]:
	# Horizontal probes keep one height. A conservative half-millimetre
	# guard preserves grazing rays and the original order inside every band.
	const HEIGHT := 0.008
	const GUARD := 0.0005
	var bands: Dictionary[int, PackedVector3Array] = {}
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		var lower := floori((minf(a.y, minf(b.y, c.y)) - GUARD) / HEIGHT)
		var upper := floori((maxf(a.y, maxf(b.y, c.y)) + GUARD) / HEIGHT)
		for row in range(lower, upper + 1):
			var strip: PackedVector3Array = bands.get(row, PackedVector3Array())
			strip.append(a)
			strip.append(b)
			strip.append(c)
			bands[row] = strip
	return bands


static func at_height(bands: Dictionary[int, PackedVector3Array], height: float) -> PackedVector3Array:
	return bands.get(floori(height / 0.008), PackedVector3Array())


# Only immutable CPU surface arrays are retained; the player's avatar
# and seated driver each get their own mesh resource when they enter.
static var _nape_samples: Array[Dictionary] = []


static func field_nape(scalp: PackedVector3Array, hair: Color, skin: Color) -> ArrayMesh:
	for entry in _nape_samples:
		if entry.hair == hair and entry.skin == skin and entry.scalp == scalp:
			return _mesh_from_samples(entry.arrays)
	var arrays := HeadDetailBank.take_nape(scalp, hair, skin)
	if arrays.is_empty():
		arrays = _fit_nape_samples(scalp, hair, skin)
	if scalp.size() <= SEGMENTS * (13 * 6 + 3):
		if _nape_samples.size() >= 2:
			_nape_samples.pop_front()
		_nape_samples.append({"scalp": scalp, "hair": hair, "skin": skin, "arrays": arrays})
	return _mesh_from_samples(arrays)


static func _fit_nape_samples(scalp: PackedVector3Array, hair: Color, skin: Color) -> Array:
	# One low-poly strip fitted directly onto the actual rear scalp. Keep
	# 40 triangles so the six-character cast remains in its old budget.
	const STEPS := 10
	const ROW := STEPS + 1
	var bands := horizontal_bands(scalp)
	var points := PackedVector3Array()
	var axes := PackedVector3Array()
	var tints := PackedColorArray()
	for band in 3:
		for step in ROW:
			var angle := PI * float(step) / STEPS
			var back := sin(angle)
			var low := lerpf(0.123, 0.070, smoothstep(0.08, 0.90, back))
			low += 0.003 * cos(angle * 10.0) * back
			var y := [low, lerpf(0.137, 0.116, back), 0.154][band] as float
			var direction := Vector3(cos(angle), 0.0, back)
			var center := Vector3(0.0, y, 0.004)
			var from := center + direction * 0.20
			var edge := center
			var strip := at_height(bands, from.y)
			for i in range(0, strip.size(), 3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(from, -direction, strip[i], strip[i + 1], strip[i + 2])
				if hit is Vector3 and (hit - edge).dot(direction) > 0.0:
					edge = hit
			points.append(edge + direction * 0.00305)
			axes.append((direction + Vector3.UP * 0.08).normalized())
			var weave := 0.044 + 0.032 * absf(cos(angle * 7.0))
			tints.append(skin.lerp(hair.lightened(weave), 0.64 if band == 0 else 0.98))
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band in 2:
		for step in STEPS:
			var p := band * ROW + step
			for index in [p, p + 1, p + ROW + 1, p, p + ROW + 1, p + ROW]:
				mesh.set_normal(axes[index])
				mesh.set_color(tints[index])
				mesh.add_vertex(points[index])
	mesh.index()
	return mesh.commit_to_arrays()


static func _complexion(p: Vector3, angle: float, character: int, base: Color,
		dock_jaw_pigment := true, commuter_midface := true, older_brow := true, surveyor_midface := true, track_midface := true, quilt_midface := true, surveyor_jaw := true, older_lower_face := true, dock_midface := true, quilt_lower_face := true) -> Color:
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
