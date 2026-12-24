extends RefCounted
## Decode only the exact bounded data-only packet. Source builds fall
## back to the author when any geometry dependency changes.
const SHARED_SOURCE := "res://street/street_vehicle_art.gd"
const SHARED_SHA := "077cce7ec421029df65e94c08b8ece47d659023073487ab25c089ef68f93ceab"
const PROCEDURAL_SOURCE := "res://street/street_vehicle_procedural.gd"
const PROCEDURAL_SHA := "d67fb1ded1ee62106b96eabaa312af5f08ab166892656370ee4d301c4c166810"
const GLASS_SOURCE := "res://street/street_traffic_glass.gd"
const GLASS_SHA := "7c9deebaba84255287429e2516a4650bb47a847bb23df79c10c1930a1f4ae756"


static func source_matches(author: String, expected: String) -> bool:
	# The exported package contains tokenized scripts, not source files.
	# Its exact producer and packet are verified in build CI.
	if not FileAccess.file_exists(author):
		return not FileAccess.file_exists(SHARED_SOURCE) and not FileAccess.file_exists(PROCEDURAL_SOURCE) and not FileAccess.file_exists(GLASS_SOURCE)
	return (FileAccess.get_sha256(author) == expected
		and FileAccess.get_sha256(SHARED_SOURCE) == SHARED_SHA
		and FileAccess.get_sha256(PROCEDURAL_SOURCE) == PROCEDURAL_SHA
		and FileAccess.get_sha256(GLASS_SOURCE) == GLASS_SHA)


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
