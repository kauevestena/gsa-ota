extends RefCounted
## Index the exact authored surface by height for painted-feature rays.
## Bands are a broad phase only; keep each original triangle, order and ray test.

const BAND_SIZE := 0.008
# A binary-exact 1/64-metre width makes the bounds of the active bin exact.
const COLUMN_SIZE := 0.015625
# Expand horizontally so nearby and boundary rays still take the original
# intersection path. The bounds are in head-local metres.
const X_GUARD := 0.0005

# Only authored avatar bind-pose triangles opt in. Cache the CPU index,
# never a renderer resource, a hit, or a probe's mutable column cache.
const INDEX_BUDGET := 1_572_864
const INDEX_LIMIT := 24
static var _index_cache: Dictionary[int, Array] = {}
static var _index_bytes := 0

# Exact authored bands and extents only. Columns and ray results remain local.
const BANK_PATH := "res://street/face_probe_index.zst"
const BANK_VERSION := "GSA_FACE_PROBE_BANK_V1"
const BANK_SIZE := 28156
const BANK_RAW_SIZE := 792368
const BANK_SHA := "9196d585e2b533abc7c470f0d071d35797d89eeb75e6f515078dfdcda4c5464d"
static var _bank_checked := false
static var _bank: Array = []
static var _bank_bytes := 0

var _bands: Dictionary[int, PackedVector3Array] = {}
var _bounds: Dictionary[int, PackedVector4Array] = {}
# Only the queried bins are made. They live with this construction-time probe,
# not with the avatar, and contain ordered indices, never meshes or ray hits.
var _columns: Dictionary[Vector2i, PackedInt32Array] = {}


func _init(triangles: PackedVector3Array, reuse_authored_index := false, bank_profile := -1) -> void:
	var key := 0
	if reuse_authored_index:
		key = hash(triangles)
		if _index_cache.has(key) and _index_cache[key][0] == triangles:
			_bands = _index_cache[key][1]
			_bounds = _index_cache[key][2]
			return
		if not _index_cache.has(key) and _take_bank(bank_profile, triangles):
			_store_index(key, triangles)
			return
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		var y_min := minf(a.y, minf(b.y, c.y))
		var y_max := maxf(a.y, maxf(b.y, c.y))
		var low := _band(y_min)
		var high := _band(y_max)
		var bounds := Vector4(minf(a.x, minf(b.x, c.x)) - X_GUARD,
			maxf(a.x, maxf(b.x, c.x)) + X_GUARD, y_min, y_max)
		for row in range(low, high + 1):
			var strip: PackedVector3Array = _bands.get(row, PackedVector3Array())
			strip.append(a)
			strip.append(b)
			strip.append(c)
			_bands[row] = strip
			var extents: PackedVector4Array = _bounds.get(row, PackedVector4Array())
			extents.append(bounds)
			_bounds[row] = extents
	if reuse_authored_index and not _index_cache.has(key):
		_store_index(key, triangles)


static func _read_bank(path: String) -> Array:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != BANK_SIZE:
		return []
	var packed := file.get_buffer(BANK_SIZE)
	var checksum := HashingContext.new()
	checksum.start(HashingContext.HASH_SHA256)
	checksum.update(packed)
	if checksum.finish().hex_encode() != BANK_SHA:
		return []
	var raw := packed.decompress(BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != BANK_RAW_SIZE:
		return []
	var packet: Variant = bytes_to_var(raw) # Data only; no object deserialization.
	if not (packet is Array and packet.size() == 3 and packet[0] == BANK_VERSION
			and packet[1] == [BAND_SIZE, X_GUARD]
			and packet[2] is Array and packet[2].size() == 6):
		return []
	for id in 6:
		var row: Variant = packet[2][id]
		if not (row is Array and row.size() == 4 and row[0] == id
				and row[1] is PackedVector3Array and row[2] is Dictionary and row[3] is Dictionary
				and row[2].is_same_typed(_bank_bands_type()) and row[3].is_same_typed(_bank_bounds_type())):
			return []
	return packet[2]


static func _bank_bands_type() -> Dictionary[int, PackedVector3Array]:
	return {}


static func _bank_bounds_type() -> Dictionary[int, PackedVector4Array]:
	return {}


func _take_bank(profile: int, triangles: PackedVector3Array) -> bool:
	if profile < 0 or profile >= 6:
		return false
	if not _bank_checked:
		_bank_checked = true
		# Avoid decoding a duplicate full asset after custom inputs have
		# already made this process approach the stock payload budget.
		if _index_bytes + BANK_RAW_SIZE <= INDEX_BUDGET:
			_stage_bank(_read_bank(BANK_PATH))
	for i in _bank.size():
		var row: Array = _bank[i]
		if row[0] != profile:
			continue
		# Retire the canonical row on its first encounter, even if the art
		# has changed. Only exact ordered input coordinates may opt in.
		_bank.remove_at(i)
		_bank_bytes -= _payload_bytes(row[1], row[2], row[3])
		if row[1].to_byte_array() != triangles.to_byte_array():
			return false
		_bands = row[2]
		_bounds = row[3]
		return true
	return false

static func _payload_bytes(triangles: PackedVector3Array,
		bands: Dictionary[int, PackedVector3Array], bounds: Dictionary[int, PackedVector4Array]) -> int:
	var bytes := triangles.size() * 12
	for row in bands:
		bytes += bands[row].size() * 12 + bounds[row].size() * 16
	return bytes


static func _stage_bank(rows: Array) -> void:
	_bank = rows
	_bank_bytes = 0
	for row: Array in rows:
		_bank_bytes += _payload_bytes(row[1], row[2], row[3])


func _store_index(key: int, triangles: PackedVector3Array) -> void:
	var bytes := _payload_bytes(triangles, _bands, _bounds)
	if bytes > INDEX_BUDGET:
		return
	# Unconsumed bank records must not increase the existing payload limit
	# or evict an index that the original cache still has room for.
	if _bank_bytes > 0 and _index_bytes + _bank_bytes + bytes > INDEX_BUDGET:
		_stage_bank([])
	while _index_cache.size() >= INDEX_LIMIT or _index_bytes + bytes > INDEX_BUDGET:
		var oldest: int = _index_cache.keys()[0]
		_index_bytes -= _index_cache[oldest][3]
		_index_cache.erase(oldest)
	_index_cache[key] = [triangles, _bands, _bounds, bytes]
	_index_bytes += bytes


func is_empty() -> bool:
	return _bands.is_empty()


func _column_indices(row: int, col: int, extents: PackedVector4Array) -> PackedInt32Array:
	var key := Vector2i(col, row)
	if _columns.has(key):
		return _columns[key]
	var members := PackedInt32Array()
	var left := col * COLUMN_SIZE
	var right := (col + 1) * COLUMN_SIZE
	for i in extents.size():
		var bounds := extents[i]
		if bounds.y < left or bounds.x > right:
			continue
		members.append(i)
	_columns[key] = members
	return members


func sample(point: Vector3, offset: float) -> Vector3:
	var nearest := 0.0
	var origin := Vector3(point.x, point.y, -0.25)
	var row := _band(point.y)
	var triangles: PackedVector3Array = _bands.get(row, PackedVector3Array())
	var extents: PackedVector4Array = _bounds.get(row, PackedVector4Array())
	# Keep the stock scan for inputs beyond local head coordinates, where
	# forming an integer bin is not necessary or could overflow its key.
	var membership: Variant = extents.size()
	if absf(point.x) <= 1.0 and absf(point.y) <= 1.0:
		membership = _column_indices(row, floori(point.x / COLUMN_SIZE), extents)
	for i: int in membership:
		var bounds := extents[i]
		if point.x < bounds.x or point.x > bounds.y or point.y < bounds.z or point.y > bounds.w:
			continue
		var corner := i * 3
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, Vector3.BACK,
			triangles[corner], triangles[corner + 1], triangles[corner + 2])
		if hit != null:
			nearest = minf(nearest, hit.z)
	return Vector3(point.x, point.y, nearest - offset)


static func _band(y: float) -> int:
	return floori(y / BAND_SIZE)
