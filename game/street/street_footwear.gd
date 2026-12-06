extends RefCounted
## Original single-surface footwear; dimensions in ankle-local metres.

const LABELS := ["field boot", "work shoe", "loafer", "dock boot", "runner", "street shoe"]
# Width, sole thickness, collar height, toe/heel contrast.
const CUTS := [
	Vector4(0.065, 0.026, 0.067, 0.03), Vector4(0.062, 0.022, 0.043, 0.08),
	Vector4(0.055, 0.013, 0.025, 0.12), Vector4(0.070, 0.029, 0.060, 0.06),
	Vector4(0.064, 0.023, 0.031, 0.32), Vector4(0.060, 0.019, 0.037, 0.22)]
const PANELS := ["#4a4433", "#3d4440", "#493c32", "#524333", "#495660", "#4f4940"]
const SOLES := ["#35332c", "#383c35", "#312b27", "#39342b", "#969486", "#777366"]
const SEGMENTS := 12


static func mesh(style: int, side: float, sole_height: float) -> ArrayMesh:
	var cut: Vector4 = CUTS[style]
	var body := Color(PANELS[style])
	var sole := Color(SOLES[style])
	var rubber := -sole_height + cut.y
	# A bevel into the outsole, a shallow rounded toe box, then a much
	# shorter upper behind it. All silhouettes keep their heel and toe contacts.
	var rings: Array[Vector4] = [
		Vector4(-sole_height, cut.x * 0.91, 0.126, -0.057),
		Vector4(-sole_height + 0.007, cut.x, 0.124, -0.057),
		Vector4(rubber - 0.003, cut.x, 0.123, -0.056),
		Vector4(rubber, cut.x * 0.94, 0.119, -0.054),
		Vector4(-0.024, cut.x * 0.88, 0.106, -0.050),
		Vector4(-0.006, cut.x * 0.83, 0.080, -0.032),
		Vector4(0.013, maxf(0.047, cut.x * 0.78), 0.061, -0.013),
		Vector4(cut.z - 0.007, maxf(0.046, cut.x * 0.73), 0.055, -0.006),
		Vector4(cut.z, maxf(0.043, cut.x * 0.68), 0.051, -0.005)]
	var colors: Array[Color] = [sole.darkened(0.28), sole.darkened(0.13), sole, sole.lightened(0.13),
		body.darkened(0.04), body.lightened(0.12), body, body.darkened(0.12), body.darkened(0.22)]
	var form := SurfaceTool.new()
	form.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rings.size() - 1:
		for v in SEGMENTS:
			var a := TAU * v / SEGMENTS
			var b := TAU * (v + 1) / SEGMENTS
			for corner in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1),
					Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
				var ring := row + int(corner.x)
				var angle := a if corner.y == 0 else b
				var point := _section(rings[ring], angle, side)
				var tangent := _section(rings[ring], angle + 0.001, side) - point
				var incline := _section(rings[row + 1], angle, side) - _section(rings[row], angle, side)
				var normal := incline.cross(tangent).normalized()
				var tint := colors[ring]
				if ring == 4 or ring == 5:
					tint = tint.lerp(sole, cut.w * maxf(0.0, -sin(angle)))
				form.set_normal(normal)
				form.set_color(tint)
				form.add_vertex(point)
	for ring in [0, rings.size() - 1]:
		var normal := Vector3.DOWN if ring == 0 else Vector3.UP
		for v in SEGMENTS:
			var a := TAU * v / SEGMENTS
			var b := TAU * (v + 1) / SEGMENTS
			var points := [Vector3(0.0, rings[ring].x, rings[ring].w),
				_section(rings[ring], a, side), _section(rings[ring], b, side)]
			if ring == 0:
				points.reverse()
			for point in points:
				form.set_normal(normal)
				form.set_color(colors[ring])
				form.add_vertex(point)
	form.index()
	return form.commit()


static func _section(ring: Vector4, angle: float, side: float) -> Vector3:
	var front := -sin(angle)
	var width := ring.y * (1.0 + front * 0.16)
	# A subtly straighter outer edge and hollowed inner midfoot.
	var toe_line := side * maxf(front, 0.0) * 0.12 * ring.y * cos(angle) * cos(angle)
	return Vector3(cos(angle) * width + toe_line, ring.x, ring.w + sin(angle) * ring.z)
