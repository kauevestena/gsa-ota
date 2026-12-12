extends RefCounted
## Immutable authoring inputs; consumers retain ordinary instance resources.
const PATH := "res://street/head_detail_samples.zst"
const PACKED_BYTES := 18634
const RAW_BYTES := 66844
const SHA256 := "b7d8c04e2e5827b4a20aeaa481e6836236a33b9682bfef080d220df70092e431"
static var _checked := false
static var _ears: Dictionary = {}
static var _nape: Array = []


static func _read(path: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() != PACKED_BYTES:
		return []
	var bytes := f.get_buffer(PACKED_BYTES)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	if digest.finish().hex_encode() != SHA256:
		return []
	var raw := bytes.decompress(RAW_BYTES, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != RAW_BYTES:
		return []
	var packet: Variant = bytes_to_var(raw)
	if not (packet is Array and packet.size() == 2 and packet[0] is Dictionary
			and packet[0].size() == 6 and packet[1] is Array and packet[1].size() == 4
			and packet[1][0] is PackedVector3Array and packet[1][0].size() == 1944
			and packet[1][1] is Color and packet[1][2] is Color and _surface(packet[1][3], 120)):
		return []
	for key in packet[0]:
		if not (key is Array and key.size() == 2 and key[0] is int and key[0] >= 0
				and key[0] < 6 and key[1] is Color and _surface(packet[0][key], 624)):
			return []
	return packet


static func _surface(a: Variant, count: int) -> bool:
	if not (a is Array and a.size() == Mesh.ARRAY_MAX and a[Mesh.ARRAY_VERTEX] is PackedVector3Array
			and a[Mesh.ARRAY_NORMAL] is PackedVector3Array and a[Mesh.ARRAY_COLOR] is PackedColorArray
			and a[Mesh.ARRAY_INDEX] is PackedInt32Array):
		return false
	var n: int = a[Mesh.ARRAY_VERTEX].size()
	return n > 0 and a[Mesh.ARRAY_NORMAL].size() == n and a[Mesh.ARRAY_COLOR].size() == n and a[Mesh.ARRAY_INDEX].size() == count


static func _load() -> void:
	if _checked:
		return
	_checked = true
	var data := _read(PATH)
	if not data.is_empty():
		_ears = data[0]
		_nape = data[1]


static func take_ears(key: Array) -> Array:
	_load()
	if not _ears.has(key):
		return []
	var arrays: Array = _ears[key]
	_ears.erase(key)
	return arrays


static func take_nape(scalp: PackedVector3Array, hair: Color, skin: Color) -> Array:
	_load()
	if _nape.is_empty() or hair != _nape[1] or skin != _nape[2] or scalp != _nape[0]:
		return []
	var arrays: Array = _nape[3]
	_nape = []
	return arrays
