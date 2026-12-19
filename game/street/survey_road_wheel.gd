extends RefCounted
## Original molded sidewall and pressed steel cover for the survey car.

const RADIUS := 0.34
const SEGMENTS := 16
const OUTER_FACE := 0.12
const SHOULDER := 0.085
const SIDEWALL_RADIUS := 0.315
const ATLAS_SIZE := 128
const COVER_BANK_PATH := "res://street/survey_wheel_cover.zst"
# 128x128 RGB8 plus its full mip chain down to 1x1.
const COVER_MIP_BYTES := 65_535

static var _mesh: ArrayMesh
static var _finish: StandardMaterial3D


static func make() -> MeshInstance3D:
	if _mesh == null:
		_mesh = _build_mesh()
		_finish = StandardMaterial3D.new()
		_finish.vertex_color_use_as_albedo = true
		_finish.albedo_texture = _build_cover()
		_finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_finish.roughness = 0.81
	var wheel := MeshInstance3D.new()
	wheel.mesh = _mesh
	wheel.material_override = _finish
	return wheel


static func _build_mesh() -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rubber := Color("#acaea6")
	for step in SEGMENTS:
		var a := TAU * float(step) / SEGMENTS
		var b := TAU * float(step + 1) / SEGMENTS
		var radial := Vector3(0.0, -cos(a), sin(a))
		var next := Vector3(0.0, -cos(b), sin(b))
		var p := radial * RADIUS - Vector3.RIGHT * OUTER_FACE
		var q := next * RADIUS - Vector3.RIGHT * OUTER_FACE
		var r := radial * RADIUS + Vector3.RIGHT * SHOULDER
		var s := next * RADIUS + Vector3.RIGHT * SHOULDER
		var t := radial * SIDEWALL_RADIUS + Vector3.RIGHT * OUTER_FACE
		var u := next * SIDEWALL_RADIUS + Vector3.RIGHT * OUTER_FACE
		var plain := Vector2(0.05, 0.05)
		_tri(mesh, Vector3.LEFT * OUTER_FACE, p, q, Vector3.LEFT, rubber, plain)
		var across := (radial + next).normalized()
		_tri(mesh, p, r, s, across, rubber, plain)
		_tri(mesh, p, s, q, across, rubber, plain)
		var bevel := (across + Vector3.RIGHT * 0.65).normalized()
		_tri(mesh, r, t, u, bevel, Color.WHITE, plain)
		_tri(mesh, r, u, s, bevel, Color.WHITE, plain)
		var mid := Vector3.RIGHT * OUTER_FACE
		_vertex(mesh, mid, Vector3.RIGHT, Color.WHITE, Vector2(0.5, 0.5))
		_vertex(mesh, t, Vector3.RIGHT, Color.WHITE, _uv(t))
		_vertex(mesh, u, Vector3.RIGHT, Color.WHITE, _uv(u))
	mesh.index()
	return mesh.commit()


static func _tri(mesh: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		normal: Vector3, shade: Color, uv: Vector2) -> void:
	_vertex(mesh, a, normal, shade, uv)
	# Godot uses clockwise front faces when viewed from the outside.
	if (b - a).cross(c - a).dot(normal) > 0.0:
		_vertex(mesh, c, normal, shade, uv)
		_vertex(mesh, b, normal, shade, uv)
	else:
		_vertex(mesh, b, normal, shade, uv)
		_vertex(mesh, c, normal, shade, uv)


static func _vertex(mesh: SurfaceTool, point: Vector3, normal: Vector3,
		shade: Color, uv: Vector2) -> void:
	mesh.set_color(shade)
	mesh.set_uv(uv)
	mesh.set_normal(normal)
	mesh.add_vertex(point)


static func _uv(point: Vector3) -> Vector2:
	return Vector2(point.z, -point.y) * (0.47 / SIDEWALL_RADIUS) + Vector2(0.5, 0.5)


static func _build_cover() -> ImageTexture:
	var packed := FileAccess.get_file_as_bytes(COVER_BANK_PATH) if FileAccess.file_exists(COVER_BANK_PATH) else PackedByteArray()
	if not packed.is_empty():
		var bytes := packed.decompress(COVER_MIP_BYTES, FileAccess.COMPRESSION_ZSTD)
		if bytes.size() == COVER_MIP_BYTES:
			return ImageTexture.create_from_image(Image.create_from_data(
				ATLAS_SIZE, ATLAS_SIZE, true, Image.FORMAT_RGB8, bytes))
	return ImageTexture.create_from_image(_paint_cover())


static func _paint_cover() -> Image:
	var image := Image.create_empty(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGB8)
	var rubber := Color("#333630")
	var steel := Color("#8e948b")
	var deep := Color("#404642")
	for y in ATLAS_SIZE:
		for x in ATLAS_SIZE:
			var uv := (Vector2(x + 0.5, y + 0.5) / ATLAS_SIZE - Vector2(0.5, 0.5)) / 0.47
			var radius := uv.length()
			# No pigment extends past radius 1. The outer band ends at
			# 0.965 + 0.021; even the offset valve stays inside 0.674.
			if radius >= 1.0:
				image.set_pixel(x, y, rubber)
				continue
			var angle := atan2(uv.y, uv.x)
			var color := rubber
			# Two faint molded sidewall bands and a weathered satin edge.
			color = color.lerp(Color("#454941"), _band(radius, 0.835, 0.016))
			color = color.lerp(Color("#292c28"), _band(radius, 0.965, 0.021))
			color = color.lerp(Color("#51564e"), 1.0 - smoothstep(0.717, 0.74, radius))
			color = color.lerp(steel, 1.0 - smoothstep(0.648, 0.707, radius))
			color = color.lerp(Color("#a7aca1"), _band(radius, 0.672, 0.021))
			var slot_angle := absf(wrapf(angle + 0.26, -PI / 4.0, PI / 4.0))
			var slots := (1.0 - smoothstep(0.12, 0.23, slot_angle)) * \
				smoothstep(0.32, 0.37, radius) * (1.0 - smoothstep(0.54, 0.59, radius))
			color = color.lerp(deep, slots * 0.96)
			# A darker press around the small hub sets it into the outer
			# steel dish. The shoulder of the hub catches a matte highlight.
			color = color.lerp(Color("#626960"), _band(radius, 0.295, 0.032))
			color = color.lerp(Color("#646d64"), 1.0 - smoothstep(0.16, 0.23, radius))
			color = color.lerp(Color("#aeb3a5"), _band(radius, 0.143, 0.032))
			var bearing := absf(wrapf(angle - PI * 0.25, -PI * 0.25, PI * 0.25))
			var stud := Vector2(radius * cos(bearing) - 0.219, radius * sin(bearing)).length()
			color = color.lerp(Color("#484f48"), 1.0 - smoothstep(0.027, 0.047, stud))
			color = color.lerp(Color("#b7b7a1"), 1.0 - smoothstep(0.014, 0.029, stud))
			# An off-center black valve mark breaks the fourfold symmetry.
			var valve := uv.distance_to(Vector2(-0.57, 0.235))
			color = color.lerp(Color("#30352f"), 1.0 - smoothstep(0.026, 0.057, valve))
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return image


static func _band(value: float, center: float, width: float) -> float:
	return 1.0 - smoothstep(width * 0.35, width, absf(value - center))
