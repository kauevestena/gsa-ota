extends Node3D
## Original low-poly street character. Geometry is in metres, with -Z forward.
## Tapered cross-sections retain a PS2-era silhouette without cube limbs.

const Wardrobe = preload("res://street/street_wardrobe.gd")

var jacket := Color("#59624f")
var trousers := Color("#3a454c")
var skin := Color("#a67f61")
var hair := Color("#392f2b")
var variant := 0
var surveyor := false
var outfit_id := ""

var _body := Node3D.new()
var _hips: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _shoulders: Array[Node3D] = []
var _elbows: Array[Node3D] = []


func _ready() -> void:
	add_child(_body)
	var top_style := variant % Wardrobe.LOOKS.size()
	outfit_id = "survey vest" if surveyor else Wardrobe.LOOKS[top_style]
	var cloth_tone := Wardrobe.cloth_tone(jacket, top_style, surveyor)
	var cloth := _material(cloth_tone)
	var top := _material(Color.WHITE)
	top.resource_name = outfit_id
	top.albedo_texture = Wardrobe.texture(cloth_tone, top_style, surveyor)
	top.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var seams := _material(cloth_tone.darkened(0.12))
	var pants := _material(trousers)
	var shoes := _material(trousers.darkened(0.52))
	var complexion := _material(skin)
	var hair_mat := _material(hair)
	var collar := _material(jacket.lightened(0.15))
	# Waist, ribcage and sloped shoulders. The upper arms start inside the sleeve.
	var build := [1.0, 0.94, 1.05, 0.97, 1.02][variant % 5] as float
	_form(_body, Vector3.ZERO, [
		Vector4(0.89, 0.154 * build, 0.103, 0.015), Vector4(1.02, 0.159 * build, 0.101, 0.003),
		Vector4(1.18, 0.169 * build, 0.103, -0.009), Vector4(1.36, 0.200 * build, 0.116, -0.006),
		Vector4(1.43, 0.175 * build, 0.093, 0.006), Vector4(1.48, 0.075, 0.065, 0.003)], top)
	_form(_body, Vector3.ZERO, [
		Vector4(0.86, 0.124, 0.079, 0.011), Vector4(0.91, 0.152, 0.100, 0.013),
		Vector4(0.99, 0.151, 0.092, 0.004)], pants)
	_form(_body, Vector3.ZERO, [
		Vector4(1.413, 0.084, 0.070, 0.001), Vector4(1.475, 0.070, 0.061, 0),
		Vector4(1.510, 0.052, 0.047, -0.005)], collar)
	_form(_body, Vector3.ZERO, [
		Vector4(1.44, 0.053, 0.050, 0), Vector4(1.57, 0.053, 0.048, -0.008)], complexion)
	_head(complexion, hair_mat)
	if not surveyor and variant == 2:
		_form(_body, Vector3.ZERO, [
			Vector4(1.658, 0.081, 0.094, 0.006), Vector4(1.693, 0.086, 0.098, 0.006),
			Vector4(1.747, 0.070, 0.077, 0.012), Vector4(1.773, 0.020, 0.031, 0.015)],
			_material(Color("#535052")), 10)
	for side: float in [-1.0, 1.0]:
		var shoulder := _pivot(_body, Vector3(side * 0.174 * build, 1.368, -0.001))
		shoulder.rotation.z = side * 0.125
		_form(shoulder, Vector3.ZERO, [
			Vector4(-0.288, 0.046, 0.050, 0.002), Vector4(-0.164, 0.061, 0.062, 0.003),
			Vector4(-0.033, 0.073, 0.076, 0.006), Vector4(0.047, 0.053, 0.062, 0.008)], cloth, 7)
		var elbow := _pivot(shoulder, Vector3(side * 0.011, -0.266, 0.003))
		var rolled := variant == 2 or variant == 4
		var sleeve_end := -0.075 if rolled else -0.191
		var cuff_width := 0.044 if rolled else 0.037
		# End skin geometry inside each cuff instead of layering an entire
		# forearm underneath it, which can show skin through a bent sleeve.
		var wrist: Array[Vector4] = [Vector4(-0.229, 0.029, 0.030, -0.016)]
		if rolled:
			wrist.append(Vector4(-0.140, 0.037, 0.039, -0.010))
		wrist.append(Vector4(sleeve_end + 0.020, cuff_width - 0.003, 0.037, -0.008))
		_form(elbow, Vector3.ZERO, wrist, complexion, 7)
		_form(elbow, Vector3.ZERO, [
			Vector4(sleeve_end, cuff_width, 0.043, -0.008),
			Vector4(sleeve_end + 0.019, cuff_width + 0.001, 0.045, -0.007),
			Vector4(-0.015, 0.048, 0.052, 0.001),
			Vector4(0.054, 0.045, 0.048, 0.004)], seams, 7)
		_form(elbow, Vector3.ZERO, [
			Vector4(-0.321, 0.021, 0.024, -0.026), Vector4(-0.269, 0.033, 0.033, -0.022),
			Vector4(-0.218, 0.029, 0.028, -0.017)], complexion, 7)
		var hip := _pivot(_body, Vector3(side * 0.083, 0.884, 0.006))
		_form(hip, Vector3.ZERO, [
			Vector4(-0.469, 0.055, 0.054, -0.015), Vector4(-0.407, 0.066, 0.066, -0.012),
			Vector4(-0.253, 0.071, 0.076, -0.004),
			Vector4(-0.061, 0.078, 0.090, 0.003), Vector4(0.054, 0.068, 0.081, 0.004)], pants, 7)
		var knee := _pivot(hip, Vector3(0, -0.424, -0.010))
		_form(knee, Vector3.ZERO, [
			Vector4(-0.381, 0.046, 0.052, 0.004), Vector4(-0.211, 0.056, 0.061, 0.014),
			Vector4(-0.078, 0.063, 0.066, 0.009), Vector4(0.002, 0.066, 0.067, 0),
			Vector4(0.054, 0.054, 0.055, 0.001)], pants, 7)
		_form(knee, Vector3.ZERO, [
			Vector4(-0.453, 0.059, 0.126, -0.057), Vector4(-0.421, 0.063, 0.128, -0.057),
			Vector4(-0.365, 0.046, 0.078, -0.019), Vector4(-0.339, 0.039, 0.050, 0)], shoes, 8)
		_hips.append(hip)
		_knees.append(knee)
		_shoulders.append(shoulder)
		_elbows.append(elbow)


func stride(phase: float, amount: float, leg_swing: float) -> void:
	var step_offset := 0.0 if surveyor else float(variant % 3 - 1) * 0.035
	_body.position.y = (0.005 + 0.018 * absf(sin(phase))) * amount
	_body.rotation.y = -sin(phase) * 0.044 * amount
	_body.rotation.z = (0.012 + step_offset + sin(phase) * 0.024) * amount
	for side in 2:
		var step := sin(phase + PI * side)
		_hips[side].rotation.x = step * amount * leg_swing
		_knees[side].rotation.x = -maxf(0.0, step) * 0.31 * amount
		_shoulders[side].rotation.x = -step * (0.28 + step_offset) * amount
		_elbows[side].rotation.x = 0.10 + step_offset + maxf(0.0, -step) * 0.17 * amount


func _head(complexion: Material, hair_mat: Material) -> void:
	# Jaw, cheeks, brow and crown; the forward edge changes with each ring.
	_form(_body, Vector3.ZERO, [
		Vector4(1.502, 0.039, 0.053, -0.026), Vector4(1.538, 0.061, 0.068, -0.021),
		Vector4(1.591, 0.075, 0.081, -0.012), Vector4(1.648, 0.078, 0.083, -0.001),
		Vector4(1.700, 0.072, 0.078, 0.007), Vector4(1.739, 0.039, 0.050, 0.011),
		Vector4(1.750, 0.004, 0.007, 0.016)], complexion, 12)
	var height := 0.026 if variant == 3 else 0.0
	_form(_body, Vector3.ZERO, [
		Vector4(1.665, 0.077, 0.078, 0.008), Vector4(1.705, 0.076, 0.082, 0.010),
		Vector4(1.744 + height, 0.050, 0.059, 0.013),
		Vector4(1.757 + height, 0.005, 0.009, 0.014)], hair_mat, 12)
	_form(_body, Vector3.ZERO, [
		Vector4(1.530 if variant == 1 or variant == 4 else 1.587, 0.062, 0.032, 0.054),
		Vector4(1.633, 0.078, 0.047, 0.044), Vector4(1.696, 0.075, 0.055, 0.028)], hair_mat, 10)
	var eye := _material(hair.darkened(0.35))
	var lip := _material(skin.darkened(0.27))
	for side: float in [-1.0, 1.0]:
		_form(_body, Vector3(side * 0.073, 1.599, 0.001), [
			Vector4(-0.028, 0.009, 0.010, 0), Vector4(-0.002, 0.015, 0.017, 0),
			Vector4(0.023, 0.010, 0.013, 0)], complexion, 6)
		_form(_body, Vector3(side * 0.033, 1.621, -0.080), [
			Vector4(-0.004, 0.009, 0.003, 0), Vector4(0.004, 0.011, 0.004, 0)], eye, 6)
	_form(_body, Vector3(0, 1.596, -0.086), [
		Vector4(-0.009, 0.012, 0.010, -0.008), Vector4(0.001, 0.011, 0.018, -0.006),
		Vector4(0.035, 0.007, 0.007, 0.002)], complexion, 7)
	_form(_body, Vector3(0, 1.556, -0.087), [
		Vector4(-0.003, 0.017, 0.004, 0), Vector4(0.003, 0.018, 0.004, 0)], lip, 8)


func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	return pivot


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.88
	return material


# Each ring is (height, half-width, half-depth, fore/aft offset).
func _form(parent: Node3D, offset: Vector3, rings: Array[Vector4],
		material: Material, sides := 9) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rings.size() - 1:
		for side in sides:
			var a := TAU * side / sides
			var b := TAU * (side + 1) / sides
			var lower := rings[row]
			var upper := rings[row + 1]
			var vertices := [_vertex(lower, a), _vertex(lower, b), _vertex(upper, b),
				_vertex(lower, a), _vertex(upper, b), _vertex(upper, a)]
			for i in 6:
				var angle: float = a if i in [0, 3, 5] else b
				var ring := lower if i in [0, 1, 3] else upper
				var radial := Vector3(cos(angle) / ring.y, 0, sin(angle) / ring.z).normalized()
				var incline := (_vertex(upper, angle) - _vertex(lower, angle)).normalized()
				surface.set_normal(radial.slide(incline).normalized())
				var height_uv := inverse_lerp(rings[0].x, rings[-1].x, ring.x)
				surface.set_uv(Vector2(angle / TAU, 1.0 - height_uv))
				surface.add_vertex(vertices[i])
	# Flat soles/caps, with separate normals from the shaded contour.
	for end: int in [0, rings.size() - 1]:
		var ring := rings[end]
		var normal := Vector3.DOWN if end == 0 else Vector3.UP
		for side in sides:
			var a := TAU * side / sides
			var b := TAU * (side + 1) / sides
			var points := [Vector3(0, ring.x, ring.w), _vertex(ring, a), _vertex(ring, b)]
			if end == 0:
				points.reverse()
			for point in points:
				surface.set_normal(normal)
				surface.set_uv(Vector2(0.50, 0.95 if end == 0 else 0.05))
				surface.add_vertex(point)
	surface.index()
	var part := MeshInstance3D.new()
	part.position = offset
	part.mesh = surface.commit()
	part.material_override = material
	parent.add_child(part)


func _vertex(ring: Vector4, angle: float) -> Vector3:
	return Vector3(ring.y * cos(angle), ring.x, ring.w + ring.z * sin(angle))
