extends RefCounted
## Original continuous face surface. Base coordinates are head-local metres;
## nose, cheeks and brow are shaped into the same shell, not stacked pieces.

const SEGMENTS := 24


static func mesh(jaw: float, nose: float, character: int) -> ArrayMesh:
	var rings: Array[Vector4] = [
		Vector4(-0.033, 0.036 * jaw, 0.053, -0.026),
		Vector4(-0.016, 0.049 * jaw, 0.060, -0.024),
		Vector4(0.003, 0.061 * jaw, 0.068, -0.021),
		Vector4(0.022, 0.067 * lerpf(1.0, jaw, 0.50), 0.074, -0.018),
		Vector4(0.042, 0.073 * lerpf(1.0, jaw, 0.21), 0.079, -0.015),
		Vector4(0.058, 0.076, 0.081, -0.012), Vector4(0.072, 0.077, 0.081, -0.008),
		Vector4(0.086, 0.078, 0.082, -0.006), Vector4(0.104, 0.078, 0.083, -0.002),
		Vector4(0.119, 0.078, 0.083, 0.000), Vector4(0.148, 0.076, 0.081, 0.005),
		Vector4(0.165, 0.072, 0.078, 0.007), Vector4(0.204, 0.039, 0.050, 0.011),
		Vector4(0.215, 0.004, 0.007, 0.016)]
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rings.size() - 1:
		for step in SEGMENTS:
			var a := TAU * step / SEGMENTS
			var b := TAU * (step + 1) / SEGMENTS
			for corner in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1),
					Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
				var i := row + int(corner.x)
				var angle := a if corner.y == 0 else b
				var p := _point(rings[i], angle, nose, character)
				var tangent := _point(rings[i], angle + 0.002, nose, character) - _point(rings[i], angle - 0.002, nose, character)
				var across := _point(rings[mini(i + 1, rings.size() - 1)], angle, nose, character) - 					_point(rings[maxi(i - 1, 0)], angle, nose, character)
				builder.set_normal(across.cross(tangent).normalized())
				builder.add_vertex(p)
	for row in [0, rings.size() - 1]:
		for step in SEGMENTS:
			var points := [Vector3(0.0, rings[row].x, rings[row].w),
				_point(rings[row], TAU * step / SEGMENTS, nose, character),
				_point(rings[row], TAU * (step + 1) / SEGMENTS, nose, character)]
			if row == 0:
				points.reverse()
			for p in points:
				builder.set_normal(Vector3.DOWN if row == 0 else Vector3.UP)
				builder.add_vertex(p)
	builder.index()
	return builder.commit()


static func _point(ring: Vector4, angle: float, nose: float, character: int) -> Vector3:
	var p := Vector3(ring.y * cos(angle), ring.x, ring.w + ring.z * sin(angle))
	var front := smoothstep(0.30, 0.93, -sin(angle))
	if front <= 0.0:
		return p
	var cheek_breadth: float = [0.046, 0.048, 0.044, 0.052, 0.045, 0.047][character]
	var cheek_strength: float = [0.0065, 0.0045, 0.006, 0.008, 0.005, 0.0075][character]
	var cheek := cheek_strength * _soft_peak(absf(p.x), cheek_breadth, 0.017) * _soft_peak(p.y, 0.060, 0.024)
	var eyebrow := 0.0035 * _soft_peak(absf(p.x), 0.041, 0.024) * _soft_peak(p.y, 0.107, 0.016)
	var eye_socket := 0.0030 * _soft_peak(absf(p.x), 0.038, 0.018) * _soft_peak(p.y, 0.086, 0.011)
	var bridge_width := lerpf(0.017, 0.011, smoothstep(0.061, 0.107, p.y))
	var nose_tip := 0.022 * nose * smoothstep(0.041, 0.057, p.y) * (1.0 - smoothstep(0.058, 0.119, p.y))
	var nose_ridge := nose_tip * _soft_peak(p.x, 0.0, bridge_width)
	var lips := 0.0033 * _soft_peak(p.x, 0.0, 0.023) * _soft_peak(p.y, 0.023, 0.012)
	p.z -= front * (cheek + eyebrow + nose_ridge + lips - eye_socket)
	return p


static func _soft_peak(at: float, center: float, radius: float) -> float:
	var t := (at - center) / radius
	return exp(-t * t)
