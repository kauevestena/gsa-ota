extends RefCounted
## Procedural headwear authoring. Loaded only on bank misses or by build tools.
const Face = preload("res://street/street_face.gd")

static func _dock_knit_arrays(matte_cuff := true) -> Array:
	# Let the cuff roll into a soft crown. One continuous shaded shell
	# replaces the overlapping cap and band without adding triangles.
	var rings: Array[Vector4] = [
		Vector4(0.121, 0.081, 0.091, 0.001),
		Vector4(0.127, 0.088, 0.098, 0.002),
		Vector4(0.143, 0.093, 0.101, 0.004),
		Vector4(0.157, 0.092, 0.098, 0.004),
		Vector4(0.162, 0.087, 0.096, 0.006),
		Vector4(0.179, 0.086, 0.092, 0.011),
		Vector4(0.201, 0.073, 0.080, 0.021),
		Vector4(0.224, 0.048, 0.056, 0.028),
		Vector4(0.240, 0.007, 0.009, 0.030)]
	var tones := PackedColorArray([Color("#454955"), Color("#707583"), Color("#8b8d96"),
		Color("#686d7b"), Color("#403f4b"), Color("#555361"), Color("#605e6d"),
		Color("#64636f"), Color("#615f6b")])
	if matte_cuff:
		# A low-contrast folded cuff reads as knit rather than a shiny band.
		tones[1] = Color("#51637d")
		tones[2] = Color("#6e8f9a")
		tones[3] = Color("#526276")
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rings.size() - 1:
		for slice in 12:
			var corners := [Vector2i(row, slice), Vector2i(row, slice + 1),
				Vector2i(row + 1, slice + 1), Vector2i(row + 1, slice)]
			for i in [0, 1, 2, 0, 2, 3]:
				var corner: Vector2i = corners[i]
				var row_id := corner.x
				var angle := TAU * corner.y / 12.0
				var before := maxi(0, row_id - 1)
				var after := mini(rings.size() - 1, row_id + 1)
				var at := _knit_cap_point(rings[row_id], angle, row_id)
				var rise := (at - _knit_cap_point(rings[before], angle, before)).normalized() + \
					(_knit_cap_point(rings[after], angle, after) - at).normalized()
				var sweep := _knit_cap_point(rings[row_id], angle + 0.003, row_id) - \
					_knit_cap_point(rings[row_id], angle - 0.003, row_id)
				var yarn := 0.025 * (0.5 + 0.5 * cos(6.0 * angle))
				builder.set_normal(rise.cross(sweep).normalized())
				builder.set_color(tones[row_id].lightened(yarn))
				builder.add_vertex(at)
	for row in [0, rings.size() - 1]:
		for slice in 12:
			var a := TAU * slice / 12.0
			var b := TAU * (slice + 1) / 12.0
			var center := _knit_cap_point(Vector4(rings[row].x, 0, 0, rings[row].w), 0.0, row)
			_cap_triangle(builder, center,
				_knit_cap_point(rings[row], a, row), _knit_cap_point(rings[row], b, row),
				Vector3.DOWN if row == 0 else Vector3.UP, tones[row])
	builder.index()
	return builder.commit_to_arrays()

static func _knit_cap_point(ring: Vector4, angle: float, row: int) -> Vector3:
	var point := _vertex(ring, angle)
	# The cuff rises over the eyes and dips toward the nape.
	var rise := -0.0058 * sin(angle) * (1.0 - smoothstep(2.0, 7.0, float(row)))
	point.y += rise
	point.x += -0.009 * smoothstep(4.0, 8.0, float(row))
	return point

static func _field_cap_arrays(washed_crown := true) -> Array:
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profiles: Array[Vector4] = [
		Vector4(0.138, 0.079, 0.091, 0.003),
		Vector4(0.164, 0.083, 0.093, 0.003),
		Vector4(0.200, 0.073, 0.080, 0.011),
		Vector4(0.223, 0.044, 0.049, 0.013),
		Vector4(0.230, 0.004, 0.007, 0.012),
	]
	var panels: Array[Color] = [Color("#475246"), Color("#505a4b"), Color("#495447"), Color("#444e43"),
		Color("#4d594a"), Color("#536052")]
	for row in range(profiles.size() - 1):
		for slice in 12:
			var corners := [Vector2i(row, slice), Vector2i(row, slice + 1),
				Vector2i(row + 1, slice + 1), Vector2i(row + 1, slice)]
			var points := PackedVector3Array()
			var normals := PackedVector3Array()
			for corner: Vector2i in corners:
				var angle := TAU * corner.y / 12.0
				points.append(_cap_panel_point(profiles[corner.x], angle, corner.x))
				var before := maxi(0, corner.x - 1)
				var after := mini(profiles.size() - 1, corner.x + 1)
				var rise := _cap_panel_point(profiles[after], angle, after) - _cap_panel_point(profiles[before], angle, before)
				var sweep := _cap_panel_point(profiles[corner.x], angle + 0.003, corner.x) - _cap_panel_point(profiles[corner.x], angle - 0.003, corner.x)
				normals.append(rise.cross(sweep).normalized())
			var panel := panels[slice >> 1]
			for vertex in [0, 1, 2, 0, 2, 3]:
				shell.set_normal(normals[vertex])
				var cloth := panel.darkened(0.17) if row == 0 and vertex <= 1 else panel
				if washed_crown and corners[vertex].x > 0:
					# The crown fades from the sewn band into washed canvas.
					# Preserve differences between panels, but not hard blocks of shine.
					var wear := [0.0, 0.22, 0.38, 0.51, 0.58][corners[vertex].x] as float
					cloth = cloth.lerp(Color("#646858"), wear)
				shell.set_color(cloth)
				shell.add_vertex(points[vertex])
	for slice in 12:
		var angle := TAU * slice / 12.0
		var next := TAU * (slice + 1) / 12.0
		_cap_triangle(shell, Vector3(0, 0.231, 0.012), _cap_panel_point(profiles[4], angle, 4),
			_cap_panel_point(profiles[4], next, 4), Vector3.UP, Color("#596454"))
	# Garment backing stays open where it rests against the scalp.
	var inset := Vector3(0.0, 0.145, 0.089)
	_cap_quad(shell, inset + Vector3(-0.043, 0.0, -0.001), inset + Vector3(0.040, 0.0, -0.001),
		inset + Vector3(0.041, 0.009, 0.002), inset + Vector3(-0.042, 0.009, 0.002), Vector3.BACK, Color("#646552"))
	var buckle := inset + Vector3(0.014, -0.001, 0.004)
	_cap_quad(shell, buckle + Vector3(-0.006, 0, 0), buckle + Vector3(0.006, 0, 0),
		buckle + Vector3(0.006, 0.011, 0), buckle + Vector3(-0.006, 0.011, 0), Vector3.BACK, Color("#877d61"))
	# The root is broad, sits into the crown and doesn't float during a
	# crouch. The farther lip bows up at the middle and retreats at the tips.
	for slice in 6:
		var x := slice / 3.0 - 1.0
		var next := (slice + 1) / 3.0 - 1.0
		var a := _cap_visor_point(x, false)
		var b := _cap_visor_point(next, false)
		var c := _cap_visor_point(next, true)
		var d := _cap_visor_point(x, true)
		var down := Vector3.DOWN * 0.004
		_cap_quad(shell, a, b, c, d, Vector3.UP, Color("#65705d"))
		_cap_quad(shell, a + down, b + down, c + down, d + down, Vector3.DOWN, Color("#3c463d"))
		_cap_quad(shell, d, c, c + down, d + down, Vector3.FORWARD, Color("#85836a"))
		if slice == 0:
			_cap_quad(shell, a, d, d + down, a + down, Vector3.LEFT, Color("#5c6554"))
		elif slice == 5:
			_cap_quad(shell, b, c, c + down, b + down, Vector3.RIGHT, Color("#5c6554"))
	shell.index()
	return shell.commit_to_arrays()

static func _cap_panel_point(ring: Vector4, angle: float, row: int) -> Vector3:
	var point := _vertex(ring, angle)
	# A bit of crown rises behind the ear to make room for the nape strap.
	point.y += 0.027 * pow(maxf(0.0, sin(angle)), 8.0) * maxf(0.0, 1.0 - row * 0.5)
	return point

static func _cap_visor_point(x: float, lip: bool) -> Vector3:
	if lip:
		return Vector3(x * 0.076, 0.149 - 0.021 * x * x, -0.178 + 0.061 * x * x)
	return Vector3(x * 0.071, 0.154 - 0.013 * x * x, -0.083 + 0.062 * x * x)

static func _cap_triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		facing: Vector3, paint: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var corners := [a, b, c] if normal.dot(facing) > 0.0 else [a, c, b]
	for corner: Vector3 in corners:
		tool.set_normal(normal if normal.dot(facing) > 0.0 else -normal)
		tool.set_color(paint)
		tool.add_vertex(corner)

static func _cap_quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		facing: Vector3, paint: Color) -> void:
	_cap_triangle(tool, a, b, c, facing, paint)
	_cap_triangle(tool, a, c, d, facing, paint)

static func _hair_shell_arrays(rings: Array[Vector4], style: int, sides: int, scalp: PackedVector3Array, close_crop_points: PackedVector3Array) -> Array:
	var shape := SurfaceTool.new()
	shape.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := rings.size() - 1
	var scalp_bands: Dictionary[int, PackedVector3Array] = {}
	if style == 3:
		scalp_bands = Face.horizontal_bands(scalp)
	var vertices := close_crop_points if style == 3 else PackedVector3Array()
	if vertices.is_empty():
		for row in rings.size():
			for side in sides:
				var theta := TAU * side / sides
				vertices.append(_crop_vertex(rings[row].x, theta, row, scalp_bands) if style == 3 else
					_hair_vertex(rings[row], theta, row, style))
		# This cut is only used on face profile 4; the head node applies its
		# size/pose after the mesh. Don't ray-fit it again for the render cast.
	for row in last:
		for side in sides:
			var left := float(side) / sides
			var right := float(side + 1) / sides
			var lower := float(row) / last
			var upper := float(row + 1) / last
			var next := (side + 1) % sides
			var p := vertices[row * sides + side]
			var q := vertices[row * sides + next]
			var r := vertices[(row + 1) * sides + next]
			var u := vertices[(row + 1) * sides + side]
			_hair_triangle(shape, p, q, r, Vector2(left, lower), Vector2(right, lower), Vector2(right, upper))
			_hair_triangle(shape, p, r, u, Vector2(left, lower), Vector2(right, upper), Vector2(left, upper))
	# Return the open hairline into the head so profile views have no floating edge.
	for side in sides:
		var left := float(side) / sides
		var right := float(side + 1) / sides
		var p := vertices[side]
		var q := vertices[(side + 1) % sides]
		var inside_p := Vector3(0.88 * p.x, p.y - 0.003, p.z * 0.88)
		var inside_q := Vector3(0.88 * q.x, q.y - 0.003, q.z * 0.88)
		_hair_triangle(shape, q, p, inside_p, Vector2(right, 0), Vector2(left, 0), Vector2(left, 0))
		_hair_triangle(shape, q, inside_p, inside_q, Vector2(right, 0), Vector2(left, 0), Vector2(right, 0))
	var tip := Vector3(-0.025 if style == 1 else 0.0, rings[last].x + (0.013 if style == 1 else 0.001), rings[last].w)
	for side in sides:
		var left := float(side) / sides
		var right := float(side + 1) / sides
		var p := vertices[last * sides + side]
		var q := vertices[last * sides + (side + 1) % sides]
		_hair_triangle(shape, tip, p, q, Vector2((left + right) * 0.5, 1), Vector2(left, 1), Vector2(right, 1))
	shape.generate_normals()
	shape.index()
	return [shape.commit_to_arrays(), vertices if style == 3 else close_crop_points]

static func _hair_triangle(shape: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, uv_a: Vector2, uv_b: Vector2, uv_c: Vector2) -> void:
	shape.set_uv(Vector2(uv_a.x, (0.5 + 31.0 * uv_a.y) / 32.0))
	shape.add_vertex(a)
	shape.set_uv(Vector2(uv_b.x, (0.5 + 31.0 * uv_b.y) / 32.0))
	shape.add_vertex(b)
	shape.set_uv(Vector2(uv_c.x, (0.5 + 31.0 * uv_c.y) / 32.0))
	shape.add_vertex(c)

static func _crop_vertex(height: float, theta: float, row: int, scalp_bands: Dictionary[int, PackedVector3Array]) -> Vector3:
	var across := Vector3(cos(theta), 0.0, sin(theta))
	var y := height
	if row == 0:
		# A shallow temple recession but a lower hairline at the back.
		y += 0.028 * maxf(-across.z, 0.0) - 0.014 * maxf(across.z, 0.0)
		y += 0.014 * pow(absf(across.x), 4.0)
	var center := Vector3(0, minf(y, 0.214), 0.013)
	var ray_origin := center + across * 0.20
	var fitted := center
	var scalp := Face.at_height(scalp_bands, ray_origin.y)
	for j in range(0, scalp.size(), 3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(ray_origin, -across, scalp[j], scalp[j + 1], scalp[j + 2])
		if hit is Vector3 and across.dot(hit - fitted) > 0.0:
			fitted = hit
	var loft: float = [0.0070, 0.0052, 0.0056, 0.0040, 0.0030][row]
	fitted += across * loft
	fitted.y = y
	return fitted

static func _hair_vertex(ring: Vector4, theta: float, row: int, style: int) -> Vector3:
	var point := _vertex(ring, theta)
	if row == 0:
		var front := maxf(0.0, -sin(theta))
		var back := maxf(0.0, sin(theta))
		point.y += front * 0.044 - back * (0.031 if style == 4 else 0.013)
	if style == 1:
		# Sweep a lower crown over the receded temples. Keep the nape
		# down so the shape still reads as hair in the rear camera.
		if row == 0:
			var temple := maxf(0.0, -sin(theta)) * smoothstep(0.15, 0.80, absf(cos(theta)))
			point.y += 0.041 * temple
			# Keep the center of the nape low and taper up behind
			# the ears. Do not move the scalp or the temple line.
			var rear_slope := smoothstep(0.08, 0.47, sin(theta)) * (1.0 - smoothstep(0.65, 0.99, sin(theta)))
			point.y += 0.024 * rear_slope
		point.x -= minf(0.025, row * 0.008)
		point.y += 0.009 * sin(theta + 0.55) if row > 0 and row < 4 else 0.0
		point.z -= 0.013 * maxf(0.0, -sin(theta)) if row == 2 else 0.0
		# A soft, one-sided wave around the part, distinct from the
		# shorn and knit silhouettes. Leave the fitted hairline alone.
		var side_sweep := pow(maxf(0.0, -cos(theta + 0.20)), 2.2)
		if row == 2:
			point.x -= 0.012 * side_sweep
			point.y += 0.027 * side_sweep
		elif row == 3:
			point.x -= 0.014 * side_sweep
			point.y += 0.023 * side_sweep
		elif row == 4:
			point.y += 0.012
	elif style == 2:
		var front := maxf(0.0, -sin(theta))
		var curl_angle := theta + 0.09 * sin(2.0 * theta + 0.4) + 0.045 * row
		if row == 0:
			var fringe := absf(cos(3.0 * curl_angle))
			point.y += 0.010 * front - (0.006 + 0.020 * fringe * fringe) * front
			point.z -= 0.005 * fringe * front
		elif row < 5:
			# Stagger the tight sides and the shorter, rounder crown.
			# Deep grooves terminate above the fringe and below the tip.
			var row_phase: float = [0.0, -0.10, -0.22, 0.12, 0.21][row]
			var lobe := clampf(0.50 + 0.50 * cos(6.0 * (curl_angle + row_phase)), 0.0, 1.0)
			var growth := 0.90 + 0.10 * sin(2.0 * theta + 0.65 * row)
			var rise: float = [0.0, 0.002, 0.012, 0.021, 0.017][row]
			var depth: float = [0.0, 0.005, 0.022, 0.023, 0.013][row]
			var outward := depth * (lobe * growth - 0.20)
			point += Vector3(cos(theta) * outward, rise * (lobe - 0.26), sin(theta) * outward)

	elif style == 4 and row > 0:
		# Hair pulls toward the knot rather than following the skull
		# as a symmetric cap. Keep the fitted hairline and knot still.
		var back := maxf(0.0, sin(theta))
		var side := cos(theta)
		var crown_lift: float = [0.0, 0.004, 0.011, 0.003][row]
		var gather: float = [0.0, 0.006, 0.014, 0.002][row]
		point.y += crown_lift * (0.42 + 0.58 * back)
		point.z += gather * (0.50 + 0.50 * back)
		point.x += 0.004 * (1.0 - side * side) * sin(theta + 0.7)

	return point

static func _vertex(ring: Vector4, angle: float) -> Vector3:
	return Vector3(ring.y * cos(angle), ring.x, ring.w + ring.z * sin(angle))

static func _paint_hair_map(style: int) -> ImageTexture:
	# Original directional paint, one 64×32 shared map per cut. Integer
	# angular frequencies wrap; the tiny crown tip fades to a single tone.
	var paint := Image.create_empty(64, 32, false, Image.FORMAT_RGB8)
	for y in paint.get_height():
		var v := float(y) / (paint.get_height() - 1)
		var fade := 1.0 - smoothstep(0.74, 1.0, v)
		for x in paint.get_width():
			var theta := TAU * (float(x) + 0.5) / paint.get_width()
			var grain := 0.0
			match style:
				1: # Broad locks swept toward the part.
					var swept := theta + 1.20 * v * v + 0.12 * sin(2.0 * theta)
					grain = 0.090 * cos(7.0 * swept) + 0.055 * cos(13.0 * swept - 0.5)
					# Keep the silver swept crown, with a short darker root
					# fade behind the ears instead of a uniform lower edge.
					var nape := smoothstep(0.17, 0.86, sin(theta))
					grain -= 0.19 * nape * (1.0 - smoothstep(0.05, 0.30, v))
				2: # Quiet highlights on curl clusters, darker into the roots.
					grain = 0.050 * sin(9.0 * theta + 13.0 * v) * cos(7.0 * theta - 17.0 * v) \
						+ 0.048 * cos(8.0 * theta + 4.0 * v) + 0.024 * sin(23.0 * theta - 8.0 * v)
					grain += 0.063 * smoothstep(0.10, 0.48, v) * cos(6.0 * theta + 1.6 * v)
				3: # Crop fades toward skin at the temples and nape.
					grain = 0.046 * cos(17.0 * theta + 6.0 * v) * sin(29.0 * v - 7.0 * theta) 						+ 0.082 * (1.0 - smoothstep(0.0, 0.34, v))
				4: # Gathered toward the tie at the back.
					var gathered := theta + (0.45 - 0.38 * v) * sin(theta - PI * 0.5)
					grain = 0.076 * cos(9.0 * gathered - 3.0 * v) 						+ 0.037 * cos(16.0 * gathered + 1.0)
			var value := 0.82 + fade * (grain + 0.032 * cos(2.0 * theta - 3.0 * v) + 0.022 * cos(31.0 * theta + 9.0 * v))
			paint.set_pixel(x, y, Color(value, value, value))
	paint.generate_mipmaps()
	var texture := ImageTexture.create_from_image(paint)
	return texture

