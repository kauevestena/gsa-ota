extends RefCounted

const HeadDetailBank = preload("res://street/street_head_detail_bank.gd")
## Original pinna in head-local metres. The attachment sits inside the head;
## the helix, recessed bowl, tragus and rounded lobe are one surface.

# (Height from the center, depth, local rim projection) in metres.
const OUTLINE := [
	Vector3(0.029, 0.004, 0.004), Vector3(0.025, 0.013, 0.007),
	Vector3(0.016, 0.018, 0.008), Vector3(0.003, 0.018, 0.007),
	Vector3(-0.010, 0.014, 0.005), Vector3(-0.022, 0.007, 0.002),
	Vector3(-0.025, -0.001, 0.000), Vector3(-0.020, -0.009, 0.001),
	Vector3(-0.010, -0.010, 0.002), Vector3(-0.002, -0.015, 0.006),
	Vector3(0.008, -0.010, 0.003), Vector3(0.019, -0.010, 0.004),
	Vector3(0.026, -0.006, 0.004),
]
# Height, depth, projection, and lobe fullness vary by original cast design.
const PROFILES := [
	Vector4(1.00, 1.00, 1.00, 0.94), Vector4(0.95, 1.04, 0.86, 1.04),
	Vector4(1.04, 0.93, 0.89, 0.92), Vector4(1.07, 1.06, 1.08, 1.08),
	Vector4(1.04, 0.98, 0.94, 0.86), Vector4(0.92, 0.90, 0.87, 0.97),
]


# Keep CPU-only copies of the original paired pinna surfaces. The cast
# can use distinct complexions, and each rig still owns a fresh mesh.
const EAR_SURFACE_LIMIT := 8
static var _ear_surfaces: Dictionary = {}


static func mesh_pair(character: int, skin: Color) -> ArrayMesh:
	var key := [character, skin]
	if not _ear_surfaces.has(key):
		if _ear_surfaces.size() >= EAR_SURFACE_LIMIT:
			_ear_surfaces.erase(_ear_surfaces.keys()[0])
		var baked := HeadDetailBank.take_ears(key)
		_ear_surfaces[key] = _paired_arrays(character, skin) if baked.is_empty() else baked
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _ear_surfaces[key])
	return mesh


static func _paired_arrays(character: int, skin: Color, dock_pigment := true, older_pigment := true) -> Array:
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [-1.0, 1.0]:
		_append_shell(builder, side, character, skin, dock_pigment, older_pigment)
	builder.generate_normals()
	builder.index()
	return builder.commit_to_arrays()


static func _append_shell(builder: SurfaceTool, side: float, character: int, skin: Color, dock_pigment := true, older_pigment := true) -> void:
	var profile: Vector4 = PROFILES[character]
	var rings: Array[PackedVector3Array] = []
	var tones: Array[PackedColorArray] = []
	for row in 4:
		var ring := PackedVector3Array()
		var tint := PackedColorArray()
		for p: Vector3 in OUTLINE:
			var lobe := smoothstep(0.0, 0.021, -p.x)
			var contour := [0.68, 1.0, 0.84, 0.53][row] as float
			var depth := p.y * contour * profile.y * lerpf(1.0, profile.w, lobe)
			var height := p.x * contour * profile.x
			var reach := 0.062
			match row:
				1: reach = 0.079 + p.z * 0.44 * profile.z
				2: reach = 0.081 + p.z * profile.z
				3: reach = 0.075 + p.z * 0.19
			# The bowl is shifted forward between the rim and the tragus.
			var center := -0.002 if row == 3 else 0.002
			ring.append(Vector3(side * reach, 0.063 + height, center + depth))
			var warmth := [0.0, 0.12, 0.19, 0.26][row] as float
			var shade := [0.0, 0.01, 0.0, 0.14][row] as float
			var color := skin.lerp(Color("#b77966"), warmth).darkened(shade * (1.0 - 0.65 * lobe))
			if dock_pigment and character == 3:
				# Exposed helix catches reflected light; the recessed concha
				# stays darker. The inboard junction and lobe are unchanged.
				if row == 2:
					var upper := smoothstep(-0.009, 0.021, p.x)
					color=color.lightened(0.095*upper*(1.0-lobe))
				elif row == 3:
					var bowl := smoothstep(-0.016,0.008,p.x)*(1.0-0.55*lobe)
					color=color.darkened(0.13*bowl)
			if older_pigment and character == 1:
				# The exposed rim is warmer; the small cartilage fold above
				# the lobe separates from the shaded inner bowl.
				if row == 2:
					color = color.lerp(Color("#c59278"), 0.14 * smoothstep(-0.015, 0.025, p.x))
					color = color.lightened(0.065 * smoothstep(-0.004, 0.023, p.x))
				elif row == 3:
					color = color.darkened(0.15 * smoothstep(-0.020, 0.007, p.x))
			tint.append(color)
		rings.append(ring)
		tones.append(tint)

	for row in rings.size() - 1:
		for i in OUTLINE.size():
			var j := (i + 1) % OUTLINE.size()
			var quad: Array[Vector2i] = [Vector2i(row, i), Vector2i(row, j), Vector2i(row + 1, j),
				Vector2i(row, i), Vector2i(row + 1, j), Vector2i(row + 1, i)]
			# Handedness is mirrored across the face. Reverse each triangle
			# as a group rather than inverting its lighting normals.
			if side > 0.0:
				quad.reverse()
			for point in quad:
				_vertex(builder, rings, tones, point.x, point.y)
	# The inboard cap is embedded in the skull, and the outer cap is the
	# recessed bowl. Both use shared perimeter positions.
	for row in [0, rings.size() - 1]:
		var outer: bool = row != 0
		var center := Vector3(side * (0.074 if outer else 0.062), 0.063, -0.004 if outer else 0.002)
		var color := skin.lerp(Color("#bc826c"), 0.32).darkened(0.19) if outer else skin
		if outer and dock_pigment and character == 3:
			color=color.darkened(0.085)
		if outer and older_pigment and character == 1:
			color = color.darkened(0.08)
		for i in OUTLINE.size():
			var j := (i + 1) % OUTLINE.size()
			builder.set_color(color)
			builder.add_vertex(center)
			var reverse: bool = outer == (side > 0.0)
			_vertex(builder, rings, tones, row, j if reverse else i)
			_vertex(builder, rings, tones, row, i if reverse else j)


static func _vertex(builder: SurfaceTool, rings: Array[PackedVector3Array], colors: Array[PackedColorArray],
		row: int, at: int) -> void:
	builder.set_color(colors[row][at])
	builder.add_vertex(rings[row][at])
