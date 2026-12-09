extends RefCounted
## Index the exact authored surface by height for painted-feature rays.
## Bands are a broad phase only; keep each original triangle, order and ray test.

const BAND_SIZE := 0.008
var _bands: Dictionary[int, PackedVector3Array] = {}


func _init(triangles: PackedVector3Array) -> void:
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		var low := _band(minf(a.y, minf(b.y, c.y)))
		var high := _band(maxf(a.y, maxf(b.y, c.y)))
		for row in range(low, high + 1):
			var strip: PackedVector3Array = _bands.get(row, PackedVector3Array())
			strip.append(a)
			strip.append(b)
			strip.append(c)
			_bands[row] = strip


func is_empty() -> bool:
	return _bands.is_empty()


func sample(point: Vector3, offset: float) -> Vector3:
	var nearest := 0.0
	var origin := Vector3(point.x, point.y, -0.25)
	var triangles: PackedVector3Array = _bands.get(_band(point.y), PackedVector3Array())
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		if point.y < minf(a.y, minf(b.y, c.y)) or point.y > maxf(a.y, maxf(b.y, c.y)):
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, Vector3.BACK, a, b, c)
		if hit != null:
			nearest = minf(nearest, hit.z)
	return Vector3(point.x, point.y, nearest - offset)


static func _band(y: float) -> int:
	return floori(y / BAND_SIZE)
