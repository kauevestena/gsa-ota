extends RefCounted
## Decode only the exact bounded data-only packet. Source builds fall
## back to the author when any geometry dependency changes.
const SHARED_SOURCE := "res://street/street_vehicle_art.gd"
const SHARED_SHA := "0885db674740fd0fcc3f3bc3cf7edf3aa21e0e8a912be759bd20594d9baad1c6"
const PROCEDURAL_SOURCE := "res://street/street_vehicle_procedural.gd"
const PROCEDURAL_SHA := "9a1a9b08da914d14259b8dd585726587036cd874464ce54042148f230fcfa7c0"
const GLASS_SOURCE := "res://street/street_traffic_glass.gd"
const GLASS_SHA := "2b9c0d795993a941c591465f856b4db42ced3f5b43d4fe8af15f29049bc4de7d"
const GLASS_PAINTER_SOURCE := "res://street/street_traffic_atlas_painter.gd"
const GLASS_PAINTER_SHA := "2b62218ac4187779ced2413d32cb4c61176ddda669c5974413881691d566e6da"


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
