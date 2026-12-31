extends RefCounted
## MMS Gate A: camera right/down/forward and absolute ENU in metres.
## Scientific coordinates stay in scalar binary64 and PackedFloat64Array.


static func _reject(reason: String) -> Dictionary:
	return {"reason": reason}


static func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))


static func _valid_vector(value: Variant, size: int) -> bool:
	if not (value is Array or value is PackedFloat64Array) or value.size() != size:
		return false
	for component in value:
		if not _finite_number(component):
			return false
	return true


static func _valid_intrinsics(k: Dictionary) -> bool:
	for key in ["width", "height", "fx", "fy"]:
		if not _finite_number(k.get(key)) or k[key] <= 0:
			return false
	return (_finite_number(k.get("cx")) and _finite_number(k.get("cy"))
		and _finite_number(k.get("k1", 0.0)) and _finite_number(k.get("k2", 0.0)))


static func _inside(k: Dictionary, u: float, v: float) -> bool:
	return u >= 0 and v >= 0 and u < k.width and v < k.height


static func _dot(a: PackedFloat64Array, b: PackedFloat64Array) -> float:
	return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


static func _length(v: PackedFloat64Array) -> float:
	return sqrt(_dot(v, v))


static func _unit(v: PackedFloat64Array) -> PackedFloat64Array:
	var n := _length(v)
	if n <= 1e-12 or not is_finite(n):
		return PackedFloat64Array()
	return PackedFloat64Array([v[0] / n, v[1] / n, v[2] / n])


static func project(k: Dictionary, position: Variant) -> Dictionary:
	if not _valid_intrinsics(k) or not _valid_vector(position, 3):
		return _reject("invalid_input")
	return _project_known_intrinsics(k, float(position[0]), float(position[1]), float(position[2]))


# Callers with built-in calibration do not need to validate it for every pixel.
static func _project_known_intrinsics(k: Dictionary, right: float, down: float, z: float) -> Dictionary:
	if not is_finite(right) or not is_finite(down) or not is_finite(z):
		return _reject("invalid_input")
	if z <= 0:
		return _reject("behind_camera")
	var x: float = right / z
	var y: float = down / z
	var r2 := x * x + y * y
	var scale: float = 1.0 + k.get("k1", 0.0) * r2 + k.get("k2", 0.0) * r2 * r2
	var u: float = k.cx + k.fx * scale * x
	var v: float = k.cy + k.fy * scale * y
	if not is_finite(u) or not is_finite(v) or scale <= 0.0:
		return _reject("invalid_projection")
	if not _inside(k, u, v):
		return _reject("outside_image")
	return {"pixel": [u, v]}


static func ray(k: Dictionary, pixel: Variant) -> Dictionary:
	if not _valid_intrinsics(k) or not _valid_vector(pixel, 2):
		return _reject("invalid_input")
	if not _inside(k, pixel[0], pixel[1]):
		return _reject("outside_image")
	var x: float = (pixel[0] - k.cx) / k.fx
	var y: float = (pixel[1] - k.cy) / k.fy
	var rd := sqrt(x * x + y * y)
	if rd == 0.0:
		return {"direction": [0.0, 0.0, 1.0]}
	var ru := rd
	var k1: float = k.get("k1", 0.0)
	var k2: float = k.get("k2", 0.0)
	for _iteration in range(40):
		var r2 := ru * ru
		var derivative := 1.0 + 3.0 * k1 * r2 + 5.0 * k2 * r2 * r2
		if not is_finite(derivative) or derivative <= 1e-12:
			return _reject("radial_inverse_invalid")
		var residual := ru * (1.0 + k1 * r2 + k2 * r2 * r2) - rd
		if absf(residual) <= 1e-12:
			var direction := _unit(PackedFloat64Array([x * ru / rd, y * ru / rd, 1.0]))
			if direction.is_empty():
				return _reject("radial_inverse_invalid")
			return {"direction": Array(direction)}
		ru -= residual / derivative
		if not is_finite(ru) or ru < 0:
			return _reject("radial_inverse_invalid")
	return _reject("radial_inverse_nonconvergent")


static func _insufficient_parallax(cosine: float) -> bool:
	return acos(absf(cosine)) < deg_to_rad(5.0)


static func triangulate(a: Dictionary, b: Dictionary, max_forward_m: float = INF) -> Dictionary:
	if is_nan(max_forward_m) or max_forward_m <= 0.0:
		return _reject("invalid_input")
	for view in [a, b]:
		if not _valid_vector(view.get("origin"), 3) or not _valid_vector(view.get("direction"), 3):
			return _reject("invalid_input")
	var u := _unit(PackedFloat64Array(a.direction))
	var v := _unit(PackedFloat64Array(b.direction))
	return _triangulate_units(a.origin, b.origin, u, v, max_forward_m)


# Internal path for validated, immutable facade observations. Public callers
# still validate and normalize both views above. Reuse the same binary64
# unit arrays and exact arithmetic order, not rounded or renormalized rays.
static func _triangulate_units(origin_a: Variant, origin_b: Variant,
		u: PackedFloat64Array, v: PackedFloat64Array, max_forward_m: float = INF) -> Dictionary:
	if u.is_empty() or v.is_empty():
		return _reject("invalid_direction")
	# Use the same binary64 scalar operations as the temporary arrays,
	# without constructing a baseline or separation vector for each pair.
	var east := float(origin_b[0]) - float(origin_a[0])
	var north := float(origin_b[1]) - float(origin_a[1])
	var up := float(origin_b[2]) - float(origin_a[2])
	var baseline := sqrt(east * east + north * north + up * up)
	if not is_finite(baseline):
		return _reject("invalid_input")
	if baseline <= 1e-9:
		return _reject("coincident_views")
	var c := clampf(_dot(u, v), -1.0, 1.0)
	if _insufficient_parallax(c):
		return _reject("insufficient_parallax")
	var d := u[0] * east + u[1] * north + u[2] * up
	var e := v[0] * east + v[1] * north + v[2] * up
	var denominator := 1.0 - c * c
	var s := (d - c * e) / denominator
	var t := (c * d - e) / denominator
	if not is_finite(s) or not is_finite(t):
		return _reject("invalid_input")
	if s <= 0 or t <= 0:
		return _reject("behind_ray")
	if s > max_forward_m or t > max_forward_m:
		return _reject("outside_range")
	var left_e := s * u[0]
	var left_n := s * u[1]
	var left_u := s * u[2]
	var right_e := east + t * v[0]
	var right_n := north + t * v[1]
	var right_u := up + t * v[2]
	var midpoint_e := float(origin_a[0]) + 0.5 * (left_e + right_e)
	var midpoint_n := float(origin_a[1]) + 0.5 * (left_n + right_n)
	var midpoint_u := float(origin_a[2]) + 0.5 * (left_u + right_u)
	var error_e := left_e - right_e
	var error_n := left_n - right_n
	var error_u := left_u - right_u
	var separation_m := sqrt(error_e * error_e + error_n * error_n + error_u * error_u)
	if not is_finite(midpoint_e) or not is_finite(midpoint_n) or not is_finite(midpoint_u) \
			or not is_finite(separation_m):
		return _reject("invalid_input")
	var midpoint: Array[float] = [midpoint_e, midpoint_n, midpoint_u]
	return {"enu_m": midpoint, "ray_separation_m": separation_m}
