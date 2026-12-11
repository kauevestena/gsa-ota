extends RefCounted
## Optional exact CPU-only samples. A used row moves into the existing
## torso cache; nodes, bindings, materials and textures stay per actor.

const PATH := "res://street/torso_geometry.zst"
const VERSION := "GSA_STREET_TORSO_GEOMETRY_V1"
const COUNT := 6
const BYTES := 21098
const RAW_BYTES := 106800
const CHECKSUM := "ae88bf80b64737713eb4f44b2fe2eb39c5cbab8b4796657bae5ce95ee68ee81d"
# Editable files also verify the producer code; the supported export command
# regenerates and compares the data before making its source-less package.
const PRODUCER := "0b0ba2dc5f067ef2e5af59575d91535e2c586a6307894a2fe4578446a25b3e9d"
const PRODUCER_METHODS := ["_torso_form", "_append_profiles", "_vertex",
	"_vest_relief", "_work_collar_relief", "_commuter_hood_relief"]

static var _checked := false
static var _pending: Array = []
# In ordinary play this remains disabled; only the packaged smoke opts in.
static var _boot_probe_rows := -1


static func begin_boot_probe() -> void:
	_boot_probe_rows = 0


static func boot_probe_rows() -> int:
	return _boot_probe_rows


static func producer_fingerprint(script: Script) -> String:
	if not script.has_source_code():
		return ""
	var source := script.get_source_code()
	var fingerprint := HashingContext.new()
	fingerprint.start(HashingContext.HASH_SHA256)
	for method: String in PRODUCER_METHODS:
		var start := source.find("\nfunc " + method + "(")
		if start < 0:
			return ""
		var stop := source.find("\nfunc ", start + 1)
		if stop < 0:
			stop = source.length()
		fingerprint.update(source.substr(start, stop - start).to_utf8_buffer())
	return fingerprint.finish().hex_encode()


static func disable_for_regeneration() -> void:
	_checked = true
	_pending.clear()


static func _read(path: String, pockets: Array) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != BYTES:
		return []
	var packed := file.get_buffer(BYTES)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != CHECKSUM:
		return []
	var bytes := packed.decompress(RAW_BYTES, FileAccess.COMPRESSION_ZSTD)
	if bytes.size() != RAW_BYTES:
		return []
	var packet: Variant = bytes_to_var(bytes)
	if not (packet is Array and packet.size() == 3 and packet[0] == VERSION
			and packet[1] == pockets and packet[2] is Array and packet[2].size() == COUNT):
		return []
	return packet[2]


static func take(key: Array, relief_method: StringName, script: Script, pockets: Array,
		cache_count: int, capacity: int) -> Array:
	# Check the exact callable family: a custom relief must stay procedural
	# even when its authored profile/rings happen to match the stock key.
	var expected: StringName = &"_vest_relief" if key[0] else (
		&"_work_collar_relief" if key[1] == 0 else (&"_commuter_hood_relief" if key[1] == 1 else &""))
	if relief_method != expected:
		return []
	if not _checked:
		_checked = true
		if (script.has_source_code() and producer_fingerprint(script) == PRODUCER
				or not script.has_source_code() and OS.has_feature("template")):
			_pending = _read(PATH, pockets)
	if _pending.is_empty():
		return []
	# Do not retain additional authored arrays on custom-heavy paths.
	if _pending.size() + cache_count + 1 > capacity:
		_pending.clear()
		return []
	for i in _pending.size():
		var row: Array = _pending[i]
		if key == row[0] and var_to_bytes(key) == var_to_bytes(row[0]):
			_pending.remove_at(i)
			if _boot_probe_rows >= 0:
				_boot_probe_rows += 1
			return row[1]
	return []
