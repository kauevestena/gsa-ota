extends RefCounted
## Original early-1990s bodywork for background traffic. No part of this
## presentation mesh is used by traffic collision, steering, or MMS.

enum Style { SEDAN, HATCHBACK, WAGON, DELIVERY }

const Glass = preload("res://street/street_traffic_glass.gd")
const Finish = preload("res://street/street_traffic_finish.gdshader")
const COMPACT_FRONT_SEAL := 3
const SEDAN_FRONT_SEAL := 4

const AXLES: Array[float] = [-1.2, 1.2]
const HUB_Y := -0.33
const WHEEL_RADIUS := 0.34
const ARCH_RADIUS := 0.367
const TIRE := Color("#252724")
const TRIM := Color("#323633")
const SHELL_TAG := Vector2(1.0, 0.0)
const PAINT_TAG := Vector2(2.0, 0.0)
const SEDAN_BONNET_TAG := Vector2(2.125, 0.0)
const SEDAN_ROOF_TAG := Vector2(3.0, 0.0)

# Cache only the CPU surface arrays for a small fleet. Each car still
# builds its own mesh and its own instance parameters on entry.
const FLEET_SURFACE_LIMIT := 6
static var _fleet_surfaces: Dictionary = {}
const DELIVERY_TIRE_SHOULDER := [Color("#464941"), Color("#2b302c"), Color("#292b26")]
const FLEET_BANK_PATH := "res://street/fleet_surfaces.zst"
const FLEET_BANK_RAW_SIZE := 781456
const FLEET_BANK_PACKED_SIZE := 65014
const FLEET_BANK_SHA256 := "0c3e76e1382ffddbb93604ea588f44196e54caa8b729c8b1505288b6aae18e8d"
static var _fleet_bank_checked := false
static var _fleet_bank: Dictionary = {}
static var _finish: ShaderMaterial
static var _fallback_builder: Script



func make_car(style: Style, paint: Color) -> MeshInstance3D:
	return _make_mesh_instance(_surface_arrays(style, paint))


static func make_fleet_car(style: Style, paint: Color, styled_body := false) -> MeshInstance3D:
	var variant := styled_body and (style == Style.WAGON or style == Style.SEDAN)
	var key := [style, paint, variant]
	if not _fleet_surfaces.has(key):
		if _fleet_surfaces.size() >= FLEET_SURFACE_LIMIT:
			_fleet_surfaces.erase(_fleet_surfaces.keys()[0])
		if not _fleet_bank_checked:
			_fleet_bank_checked = true
			_fleet_bank = _read_fleet_bank(FLEET_BANK_PATH)
		if _fleet_bank.has(key):
			_fleet_surfaces[key] = _fleet_bank[key]
			# The normal bounded surface cache takes ownership of consumed samples.
			_fleet_bank.erase(key)
		else:
			_fleet_surfaces[key] = new()._surface_arrays(style, paint, variant)
	return _make_mesh_instance(_fleet_surfaces[key])


static func _read_fleet_bank(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != FLEET_BANK_PACKED_SIZE:
		return {}
	var packed := file.get_buffer(FLEET_BANK_PACKED_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != FLEET_BANK_SHA256:
		return {}
	var raw := packed.decompress(FLEET_BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != FLEET_BANK_RAW_SIZE:
		return {}
	var data: Variant = bytes_to_var(raw) # Data only.
	if not (data is Dictionary and data.size() == 5):
		return {}
	for key in data:
		if not (key is Array and key.size() == 3 and key[0] is int
				and key[0] >= Style.SEDAN and key[0] <= Style.DELIVERY
				and key[1] is Color and key[2] is bool and (not key[2] or key[0] == Style.WAGON or key[0] == Style.SEDAN)):
			return {}
		var arrays: Variant = data[key]
		if not (arrays is Array and arrays.size() == Mesh.ARRAY_MAX
				and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array
				and arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array
				and arrays[Mesh.ARRAY_COLOR] is PackedColorArray
				and arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array
				and arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array
				and arrays[Mesh.ARRAY_INDEX] is PackedInt32Array):
			return {}
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if count <= 0 or count > 3000 or indices.size() <= 0 or indices.size() > 3200 or indices.size() % 3 != 0:
			return {}
		for attribute in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if arrays[attribute].size() != count:
				return {}
	return data


func _surface_arrays(style: Style, paint: Color, styled_body := false) -> Array:
	if _fallback_builder == null:
		_fallback_builder = load("res://street/street_vehicle_builder.gd")
	return _fallback_builder.new()._surface_arrays(style, paint, styled_body)


static func opaque_finish() -> ShaderMaterial:
	if _finish == null:
		_finish = ShaderMaterial.new()
		_finish.shader = Finish
		_finish.set_shader_parameter(&"albedo_atlas", Glass.atlas())
		_finish.set_shader_parameter(&"front_cabin", Glass.front_cabin())
	return _finish


static func _make_mesh_instance(arrays: Array) -> MeshInstance3D:
	var shell := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	shell.mesh = mesh
	shell.material_override = opaque_finish()
	return shell


static func _delivery_arch_return(edge: Vector3, body: Color) -> Color:
	var span := absf(absf(edge.z) - 1.20) / ARCH_RADIUS
	var opening := (1.0 - smoothstep(0.78, 1.0, span)) * smoothstep(-0.245, -0.09, edge.y)
	var rubber := Color("#353a37")
	rubber.a = body.a
	return body.lerp(rubber, 0.83 * opening)


static func _sedan_arch_return(edge: Vector3, body: Color) -> Color:
	var span := absf(absf(edge.z) - 1.20) / ARCH_RADIUS
	var returned := (1.0 - smoothstep(0.68, 1.0, span)) * smoothstep(-0.245, -0.085, edge.y)
	var shadow := body.darkened(0.54).lerp(Color("#383930"), 0.18)
	shadow.a = body.a
	return body.lerp(shadow, 0.82 * returned)


