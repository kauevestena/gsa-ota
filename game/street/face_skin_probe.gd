extends RefCounted
## Index the exact authored surface by height for painted-feature rays.
## Bands are a broad phase only; keep each original triangle, order and ray test.

const BAND_SIZE := 0.008
# A binary-exact 1/64-metre width makes the bounds of the active bin exact.
const COLUMN_SIZE := 0.015625
# Expand horizontally so nearby and boundary rays still take the original
# intersection path. The bounds are in head-local metres.
const X_GUARD := 0.0005

var _bands: Dictionary[int, PackedVector3Array] = {}
var _bounds: Dictionary[int, PackedVector4Array] = {}
# Only the queried bins are made. They live with this construction-time probe,
# not with the avatar, and contain ordered indices, never meshes or ray hits.
var _columns: Dictionary[Vector2i, PackedInt32Array] = {}


func _init(triangles: PackedVector3Array) -> void:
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
