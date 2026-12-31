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
const PAINTER_PATH := "res://street/street_face_painter.gd"
const FACE_BANK_VERSION := "GSA_FACE_SHELL_BANK_V1"
const FACE_BANK_PATH := "res://street/face_shells.zst"
const FACE_BANK_RAW_SIZE := 134112
const FACE_BANK_PACKED_SIZE := 22786
const FACE_BANK_SHA256 := "e98a6a65abd5d4cfdf3b151fd1c7627840bcf26a8d8043b9775f71bbb45c9a0d"
static var _painter: Script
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
		dock_jaw_pigment := true, commuter_midface := true, older_brow := true, surveyor_midface := true, track_midface := true, quilt_midface := true, older_bridge := true, surveyor_jaw := true, older_lower_face := true, dock_midface := true, quilt_lower_face := true, track_lower_face := true, commuter_lower_face := true) -> Array:
	if _painter == null:
		_painter = load(PAINTER_PATH)
	return _painter._painted_shell(jaw, nose, character, complexion, dock_jaw_pigment, commuter_midface,
		older_brow, surveyor_midface, track_midface, quilt_midface, older_bridge, surveyor_jaw, older_lower_face, dock_midface, quilt_lower_face, track_lower_face, commuter_lower_face)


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


