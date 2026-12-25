extends RefCounted
## Decode only the exact bounded data-only packet. Source builds fall
## back to the author when any geometry dependency changes.
const SHARED_SOURCE := "res://street/street_vehicle_art.gd"
const SHARED_SHA := "f0e1561d04a7c959e5f9c983cdf98128f66ffcbd6fa8cc3c4fa6edef702dcb05"
const PROCEDURAL_SOURCE := "res://street/street_vehicle_procedural.gd"
const PROCEDURAL_SHA := "f7fd1045e6ecf3a19ed5116c63782830d4af6ecb5f9053e8d5ca07d7b0a4176a"
const GLASS_SOURCE := "res://street/street_traffic_glass.gd"
const GLASS_SHA := "2b9c0d795993a941c591465f856b4db42ced3f5b43d4fe8af15f29049bc4de7d"
const GLASS_PAINTER_SOURCE := "res://street/street_traffic_atlas_painter.gd"
const GLASS_PAINTER_SHA := "f47fd330e096d6519d8ed12e98e62140944ba5a13adb397248e3d65d8de32ce7"


static func source_matches(author: String, expected: String) -> bool:
	# The exported package contains tokenized scripts, not source files.
	# Its exact producer and packet are verified in build CI.
	if not FileAccess.file_exists(author):
		return not FileAccess.file_exists(SHARED_SOURCE) and not FileAccess.file_exists(PROCEDURAL_SOURCE) and not FileAccess.file_exists(GLASS_SOURCE) \
			and not FileAccess.file_exists(GLASS_PAINTER_SOURCE)
	return (FileAccess.get_sha256(author) == expected
		and FileAccess.get_sha256(SHARED_SOURCE) == SHARED_SHA
		and FileAccess.get_sha256(PROCEDURAL_SOURCE) == PROCEDURAL_SHA
		and FileAccess.get_sha256(GLASS_SOURCE) == GLASS_SHA
		and FileAccess.get_sha256(GLASS_PAINTER_SOURCE) == GLASS_PAINTER_SHA)


static func read(path: String, raw_size: int, packed_size: int, checksum: String, vertices: int, indices: int) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != packed_size:
		return []
	var packet := file.get_buffer(packed_size)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packet)
	if digest.finish().hex_encode() != checksum:
		return []
	var raw := packet.decompress(raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != raw_size:
		return []
	var data: Variant = bytes_to_var(raw)
	if not (data is Array and data.size() == Mesh.ARRAY_MAX):
		return []
	if not (data[Mesh.ARRAY_VERTEX] is PackedVector3Array and data[Mesh.ARRAY_VERTEX].size() == vertices
		and data[Mesh.ARRAY_NORMAL] is PackedVector3Array and data[Mesh.ARRAY_NORMAL].size() == vertices
		and data[Mesh.ARRAY_COLOR] is PackedColorArray and data[Mesh.ARRAY_COLOR].size() == vertices
		and data[Mesh.ARRAY_TEX_UV] is PackedVector2Array and data[Mesh.ARRAY_TEX_UV].size() == vertices
		and data[Mesh.ARRAY_INDEX] is PackedInt32Array and data[Mesh.ARRAY_INDEX].size() == indices):
		return []
	for index: int in data[Mesh.ARRAY_INDEX]:
		if index < 0 or index >= vertices:
			return []
	return data
