extends RefCounted
## One shot of CPU-only, exact authored headwear inputs. The caller still
## creates its own mesh/materials and maintains the original texture cache.

const PATH := "res://street/headwear_samples.zst"
const AUTHOR_PATH := "res://street/street_headwear_author.gd"
const VERSION := "GSA_STREET_HEADWEAR_V1"
const RAW_BYTES := 103956
const BYTES := 42207
const CHECKSUM := "e5510fd3fcb97401175ca80ad3cc207a544200fe68298bc53a5bad3595c325b0"
const PRODUCER := "b86c8e7bf072785b9d6253299950c65c2c5a0954d52d2bad92e36c491bc0f8e1"
const SHELLS := 4
const CAPS := 2
const MAPS := 4
const CROP_POINTS := 70

static var _checked := false
static var _shells: Array = []
static var _caps: Array = []
static var _maps: Array = []
static var _crop := PackedVector3Array()
static var _smoke := Vector3i(-1, -1, -1)


static func _add_region(digest: HashingContext, source: String, first: String,
		last: String, from_end := false) -> bool:
	var start := source.rfind(first) if from_end else source.find(first)
	if start < 0:
		return false
	var end := source.length() if last.is_empty() else source.find(last, start + 1)
	if end <= start:
		return false
	digest.update(source.substr(start, end - start).to_utf8_buffer())
	return true


static func producer_fingerprint(human: Script, face: Script) -> String:
	if not human.has_source_code() or not face.has_source_code():
		return ""
	var human_source := human.get_source_code()
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	# Hair/cap/map builders sit together; include the shared vertex helper
	# and the exact conservative scalp bands without hashing unrelated art.
	if not _add_region(digest, human_source, "\nfunc _haircut(", "\nfunc _glasses("):
		return ""
	if not _add_region(digest, human_source, "\nfunc _vertex(", "", true):
		return ""
	if not _add_region(digest, face.get_source_code(), "\nstatic func horizontal_bands(", "\nstatic func field_nape("):
		return ""
	# Fingerprint the complete lazy author without parsing it on bank hits.
	var author := FileAccess.get_file_as_string(AUTHOR_PATH)
	if author.is_empty():
		return ""
	digest.update(author.to_utf8_buffer())
	return digest.finish().hex_encode()


static func disable_for_regeneration() -> void:
	_checked = true
	_shells.clear()
	_caps.clear()
	_maps.clear()
	_crop = PackedVector3Array()


static func begin_boot_probe() -> void:
	_smoke = Vector3i.ZERO


static func boot_probe_counts() -> Vector3i:
	return _smoke


static func _read(path: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() != BYTES:
		return []
	var packed := f.get_buffer(BYTES)
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(packed)
	if hash.finish().hex_encode() != CHECKSUM:
		return []
	var raw := packed.decompress(RAW_BYTES, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != RAW_BYTES:
		return []
	var packet: Variant = bytes_to_var(raw)
	if not (packet is Array and packet.size() == 5 and packet[0] == VERSION
			and packet[1] is Array and packet[1].size() == SHELLS
			and packet[2] is Array and packet[2].size() == CAPS
			and packet[3] is Array and packet[3].size() == MAPS
			and packet[4] is PackedVector3Array and packet[4].size() == CROP_POINTS):
		return []
	return packet


static func prepare(human: Script, face: Script, live_shells: int, live_caps: int, live_maps: int) -> void:
	if _checked:
		return
	_checked = true
	if human.has_source_code() or face.has_source_code():
		if producer_fingerprint(human, face) != PRODUCER:
			return
	elif not OS.has_feature("template"):
		return
	var packet := _read(PATH)
	if not packet.is_empty():
		# Never keep two sets when custom code has already seeded a cache.
		_shells = packet[1] if live_shells == 0 else []
		_caps = packet[2] if live_caps == 0 else []
		_maps = packet[3] if live_maps == 0 else []
		_crop = packet[4] if live_shells == 0 else PackedVector3Array()


static func shell(key: Array, live: int, crop: PackedVector3Array) -> Array:
	for i in _shells.size():
		var row: Array = _shells[i]
		if key != row[0] or var_to_bytes(key) != var_to_bytes(row[0]):
			continue
		_shells.remove_at(i)
		var crop_points := PackedVector3Array()
		if key[0] == 3:
			crop_points = _crop
			_crop = PackedVector3Array()
			# Stock keeps the first crop fit. Do not override it if a custom
			# fit populated the existing cache before this known shell.
			if not crop.is_empty() and crop.to_byte_array() != crop_points.to_byte_array():
				return []
		if _smoke.x >= 0:
			_smoke.x += 1
		return [row[1], crop_points]
	# A new custom construction gets the existing cache room first.
	if live + _shells.size() >= SHELLS:
		_shells.clear()
		_crop = PackedVector3Array()
	return []


static func cap(key: StringName, live: int) -> Array:
	for i in _caps.size():
		var row: Array = _caps[i]
		if row[0] == key:
			_caps.remove_at(i)
			if _smoke.y >= 0:
				_smoke.y += 1
			return row[1]
	if live + _caps.size() >= CAPS:
		_caps.clear()
	return []


static func hair_map(style: int, live: int) -> Image:
	for i in _maps.size():
		var row: Array = _maps[i]
		if row[0] == style:
			_maps.remove_at(i)
			if _smoke.z >= 0:
				_smoke.z += 1
			return Image.create_from_data(row[1], row[2], row[3], row[4], row[5])
	if live + _maps.size() >= MAPS:
		_maps.clear()
	return null
