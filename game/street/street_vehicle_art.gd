extends RefCounted
## Original early-1990s bodywork for background traffic. No part of this
## presentation mesh is used by traffic collision, steering, or MMS.

enum Style { SEDAN, HATCHBACK, WAGON, DELIVERY }

const Glass = preload("res://street/street_traffic_glass.gd")
const Finish = preload("res://street/street_traffic_finish.gdshader")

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
const FLEET_BANK_RAW_SIZE := 687792
const FLEET_BANK_PACKED_SIZE := 55896
const FLEET_BANK_SHA256 := "5a49abc727a611bf072c36d7a5a6eb3ce691ae5d8a3c764fd2f17e1bdb2b0f00"
static var _fleet_bank_checked := false
static var _fleet_bank: Dictionary = {}
static var _finish: ShaderMaterial

var _surface := SurfaceTool.new()
var _paint: Color
var _taxi_mark_panels: Array[Array] = []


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
		if count <= 0 or count > 3000 or indices.size() <= 0 or indices.size() > 3000 or indices.size() % 3 != 0:
			return {}
		for attribute in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
			if arrays[attribute].size() != count:
				return {}
	return data


func _surface_arrays(style: Style, paint: Color, styled_body := false) -> Array:
	var engraved_wagon := style == Style.WAGON and styled_body
	var taxi := style == Style.SEDAN and styled_body
	_paint = paint
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_uv2(Vector2.RIGHT)
	var delivery := style == Style.DELIVERY
	var hatch := style == Style.HATCHBACK or delivery
	var wagon := style == Style.WAGON
	# Coachbuilt fleet paint: aged petrol steel below a dusty ivory cab
	# and cargo cap. Keep the stock pressed parcel panels as their own tone.
	if delivery:
		_paint = paint.lerp(Color("#3a5e62"), 0.69)
	_body(hatch, not wagon, style == Style.HATCHBACK, delivery, engraved_wagon, taxi)
	_paint = paint
	if delivery:
		_delivery_cabin(paint.lerp(Color("#c9b69a"), 0.78))
	else:
		_greenhouse(hatch, wagon, engraved_wagon)
	_fascia(hatch, wagon, delivery, engraved_wagon)
	if wagon:
		_wagon_roof_bars()
	for side: float in [-1.0, 1.0]:
		_side_mirror(side, hatch, wagon)
		# Only the sprung shell leans. The tire contact geometry stays upright.
		for axle in AXLES:
			_surface.set_uv2(Vector2(0.0, side if axle < 0.0 else 0.0))
			_wheel(side, axle, hatch, delivery, style == Style.SEDAN, engraved_wagon)
		_surface.set_uv2(Vector2.RIGHT)
		if delivery:
			_delivery_rubber_guard(side)
	if taxi:
		_taxi_lamp()
		# Keep the stock sedan and roof-sign vertices intact as a prefix.
		for panel in _taxi_mark_panels:
			_taxi_flank_marks(panel[0], panel[1])
		_taxi_mark_panels.clear()
	_surface.index()
	return _surface.commit_to_arrays()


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


func _side_mirror(side: float, hatch: bool, wagon: bool) -> void:
	# Each mirror sits on the door line below the windscreen corner. It
	# stays inside the existing wheel-width envelope and shares the batch.
	var outer := Vector3.RIGHT * side
	var z := -0.889 if hatch else -0.866
	var inner := (0.807 if hatch else 0.824) * side
	var foot := (0.734 if hatch else 0.755) * side
	var front_tip := (0.916 if wagon else 0.923) * side
	var back_tip := (0.938 if wagon else 0.950) * side
	var front := PackedVector3Array([Vector3(inner, 0.309, z - 0.069), Vector3(front_tip, 0.325, z - 0.057),
		Vector3(front_tip, 0.380, z - 0.057), Vector3(inner, 0.389, z - 0.069)])
	var back := PackedVector3Array([Vector3(inner, 0.299, z + 0.033), Vector3(back_tip, 0.317, z + 0.017),
		Vector3(back_tip, 0.388, z + 0.017), Vector3(inner, 0.405, z + 0.033)])
	var housing := Color("#3b3c37") if hatch else _paint.darkened(0.16)
	if wagon:
		housing = Color("#8b9189")
	_quad(front[0], front[1], front[2], front[3], housing, Vector3.FORWARD)
	_quad(back[0], back[1], back[2], back[3], Color("#69716b"), Vector3.BACK)
	_quad(front[1], back[1], back[2], front[2], housing, outer)
	_quad(front[3], front[2], back[2], back[3], housing.lightened(0.10), Vector3.UP)
	_quad(back[0], back[1], front[1], front[0], TRIM, Vector3.DOWN)
	_quad(front[0], front[3], back[3], back[0], housing.darkened(0.14), -outer)
	_quad(Vector3(foot, 0.282, z - 0.028), Vector3(inner, 0.323, z - 0.028),
		Vector3(inner, 0.323, z + 0.045), Vector3(foot, 0.282, z + 0.045), TRIM, Vector3.UP)
	_quad(Vector3(foot, 0.277, z - 0.020), Vector3(inner, 0.319, z - 0.020),
		Vector3(inner, 0.319, z + 0.039), Vector3(foot, 0.277, z + 0.039), TRIM, Vector3.DOWN)


func _body(hatch: bool, pressed_shoulder: bool, compact_sill := false,
		delivery := false, engraved_wagon := false, taxi := false) -> void:
	# Cross-sections describe half-width at the belt and hood/deck height.
	# Both bodies fit the old traffic envelope and share its axle locations.
	var nose := -1.86 if hatch else -1.93
	var tail := 1.82 if hatch else 1.93
	var sections := PackedVector3Array([
		Vector3(nose, 0.70 if hatch else 0.74, 0.141),
		Vector3(nose + 0.18, 0.831 if hatch else 0.862, 0.208),
		Vector3(-0.88, 0.855 if hatch else 0.875, 0.277),
		Vector3(1.34, 0.851 if hatch else 0.878, 0.268),
		Vector3(tail - 0.16, 0.804 if hatch else 0.854, 0.235 if hatch else 0.251),
		Vector3(tail, 0.728 if hatch else 0.765, 0.210 if hatch else 0.229)])
	var rows := PackedFloat32Array()
	var press_width := (0.041 if hatch else 0.059) if pressed_shoulder else 0.0
	var sedan_hood := pressed_shoulder and not hatch
	for section in sections:
		rows.append(section.x)
	for axle in AXLES:
		for fraction: float in [-1.0, -0.83, -0.46, 0.0, 0.46, 0.83, 1.0]:
			rows.append(axle + ARCH_RADIUS * fraction)
	rows.sort()
	for index in range(rows.size() - 1):
		var za := rows[index]
		var zb := rows[index + 1]
		var a := _profile(sections, za)
		var b := _profile(sections, zb)
		if delivery:
			a.y += _utility_cowl(za)
			b.y += _utility_cowl(zb)
		var has_door_skin := pressed_shoulder and \
			za >= Glass.DOOR_SPAN.x - 0.0001 and zb <= Glass.DOOR_SPAN.y + 0.0001
		# Author only the passenger span; the cargo skin keeps its old neutral UV.
		var has_wagon_door := engraved_wagon and za >= -0.8801 and zb <= 1.2001
		var center_a := Vector3(0.0, a.y + 0.016, za)
		var center_b := Vector3(0.0, b.y + 0.016, zb)
		# Pull the stamped top edge in from the widest point at the waist.
		# Fade the shoulder back into the original front and rear panel joins.
		var press_a := _shoulder_weight(za, nose, tail)
		var press_b := _shoulder_weight(zb, nose, tail)
		for side: float in [-1.0, 1.0]:
			var sideways := Vector3.RIGHT * side
			var shoulder_a := Vector3((a.x - press_width * press_a) * side, a.y, za)
			var shoulder_b := Vector3((b.x - press_width * press_b) * side, b.y, zb)
			if sedan_hood and zb <= -0.879:
				_sedan_hood_quad(shoulder_a, shoulder_b, center_a, center_b, nose)
			elif delivery and za < -1.38:
				_delivery_bonnet(shoulder_a, shoulder_b, center_a, center_b, nose)
			elif engraved_wagon and zb <= -0.879:
				_estate_bonnet(shoulder_a, shoulder_b, center_a, center_b, nose)
			else:
				_paint_quad(shoulder_a, shoulder_b, center_b, center_a, _paint.lightened(0.062), Vector3.UP)
			var belt_a := Vector3(a.x * side, 0.11, za)
			var belt_b := Vector3(b.x * side, 0.11, zb)
			if pressed_shoulder:
				_shoulder_quad(belt_a, belt_b, shoulder_b, shoulder_a, sideways,
					Vector2(press_a, press_b) * 0.15, hatch, has_door_skin)
			elif has_wagon_door:
				var upper: Array[Vector3] = [belt_a, belt_b, shoulder_b, shoulder_a]
				_surface.set_uv2(PAINT_TAG)
				_tinted_quad(upper, PackedColorArray([_paint, _paint, _paint, _paint]),
					sideways, _wagon_door_uvs(upper))
				_surface.set_uv2(SHELL_TAG)
			else:
				_paint_quad(belt_a, belt_b, shoulder_b, shoulder_a, _paint, sideways)
			var low_a := _lower_edge(a, za, side)
			var low_b := _lower_edge(b, zb, side)
			var lower: Array[Vector3] = [low_a, low_b, belt_b, belt_a]
			var lower_color := _paint.darkened(0.11)
			var tones := PackedColorArray([
				_rocker_dust(low_a, lower_color), _rocker_dust(low_b, lower_color), lower_color, lower_color
			])
			if compact_sill:
				for i in lower.size():
					var base := lower_color if i >= 2 else _rocker_dust(lower[i], lower_color)
					var sand := Color("#9d8b73") if i >= 2 else _rocker_dust(lower[i], Color("#9d8b73"))
					tones[i] = _compact_lower_paint(lower[i].z, base, sand)
					# Return the pressed wheel opening into shadow, rather
					# than adding an extra plastic strip or changing the tire.
					if i < 2:
						var arch := absf(absf(lower[i].z) - 1.2) / ARCH_RADIUS
						var recess := 1.0 - smoothstep(.47, 1.0, arch)
						tones[i] = tones[i].lerp(Color("#393b33"), .78 * recess)
						lower[i].x -= side * .029 * recess
				low_a = lower[0]
				low_b = lower[1]
			if delivery:
				# Shade only the original cut edge. The paint fades back
				# to the body before the skirt and the unchanged beltline.
				for i in 2:
					tones[i] = _delivery_arch_return(lower[i], tones[i])
			if sedan_hood:
				# Roll the sedan's original stamped arch into shade. Keep
				# the full wheel opening and the beltline in place.
				for i in 2:
					tones[i] = _sedan_arch_return(lower[i], tones[i])
			if engraved_wagon:
				# The parked touring wagon has a molded stone guard below its
				# passenger belt. Taper it into the original end caps and
				# retain the door seams and existing road dust.
				var cladding := Color("#5d5f55")
				for i in lower.size():
					var reach := 1.0 - smoothstep(1.35, 1.82, absf(lower[i].z))
					var tone := _rocker_dust(lower[i], cladding) if i < 2 else cladding
					tones[i] = tones[i].lerp(tone, 0.73 * reach)
			var door_uv := _door_uvs(lower, hatch) if has_door_skin else PackedVector2Array()
			if has_wagon_door:
				door_uv = _wagon_door_uvs(lower)
			_tinted_quad(lower, tones, sideways, door_uv)
			if taxi and za < 0.68 and zb > -0.62:
				_taxi_mark_panels.append([lower, sideways])
			if low_a.y > -0.25 or low_b.y > -0.25:
				var inner_a := low_a - sideways * 0.045 - Vector3.UP * 0.028
				var inner_b := low_b - sideways * 0.045 - Vector3.UP * 0.028
				_quad(inner_a, inner_b, low_b, low_a, TRIM, Vector3.DOWN)
	# Close the floor and wheel backs; the low view can see between axles.
	_quad(Vector3(-0.73, -0.256, nose), Vector3(0.73, -0.256, nose),
		Vector3(0.73, -0.256, tail), Vector3(-0.73, -0.256, tail), TRIM, Vector3.DOWN)
	if compact_sill:
		_compact_sill(sections)
	# Close the broad front/rear deck so the recessed mask below reads as
	# bodywork rather than a rectangular bar perched in front of the car.
	for end: float in [-1.0, 1.0]:
		var z := nose if end < 0.0 else tail
		var at := _profile(sections, z)
		_quad(Vector3(-at.x, -0.195, z), Vector3(at.x, -0.195, z),
			Vector3(at.x, at.y, z), Vector3(-at.x, at.y, z), _paint.darkened(0.10), Vector3.BACK * end)
		_quad(Vector3(-at.x, at.y, z), Vector3(at.x, at.y, z), Vector3(0, at.y + 0.016, z),
			Vector3(0, at.y + 0.016, z), _paint.darkened(0.08), Vector3.BACK * end)
	for side: float in [-1.0, 1.0]:
		# Molded graphite door protection is broad enough to read on
		# the compact and tapers before either wheel opening.
		if compact_sill:
			var front := -0.81
			var back := 0.83
			# Follow the linear belt span, just off the original skin.
			var x0 := side * (_profile(sections, front).x + 0.006)
			var x1 := side * (_profile(sections, back).x + 0.006)
			var points: Array[Vector3] = [
				Vector3(x0, 0.065, front), Vector3(x1, 0.091, back),
				Vector3(x1, 0.135, back), Vector3(x0, 0.142, front)]
			var soot := Color("#323832")
			var leading_edge := Color("#676e60")
			_tinted_quad(points, PackedColorArray([soot, soot, leading_edge, leading_edge]),
				Vector3.RIGHT * side)
			continue
		if sedan_hood:
			# Broad graphite moulding on both sedan doors, with a lighter
			# worn cap. Taper toward the wheels and stay inside mirror width.
			var nose_z := -0.81
			var tail_z := 0.83
			var outer_a := side * (_profile(sections, nose_z).x + 0.008)
			var outer_b := side * (_profile(sections, tail_z).x + 0.008)
			var rub := Color("#3c423a")
			var cap := Color("#737a69")
			_tinted_quad([Vector3(outer_a, 0.081, nose_z), Vector3(outer_b, 0.091, tail_z),
				Vector3(outer_b, 0.142, tail_z), Vector3(outer_a, 0.150, nose_z)],
				PackedColorArray([rub, rub, cap, cap]), Vector3.RIGHT * side)
			continue
		if engraved_wagon:
			# Squared rubber rubbing strip with a worn satin cap on the
			# estate. Same two flank triangles, inside the mirror span.
			var front := -0.81
			var rear := 0.83
			var xa := side * (_profile(sections, front).x + 0.008)
			var xb := side * (_profile(sections, rear).x + 0.008)
			var rubber := Color("#45443b")
			var satin := Color("#a39b74")
			_tinted_quad([Vector3(xa, 0.071, front), Vector3(xb, 0.073, rear),
				Vector3(xb, 0.158, rear), Vector3(xa, 0.16, front)],
				PackedColorArray([rubber, rubber, satin, satin]), Vector3.RIGHT * side)
			continue
		# Keep the narrow original strip on the other bodies.
		var x := side * (0.859 if hatch else 0.881)
		_quad(Vector3(x, 0.100, -0.81), Vector3(x, 0.100, 0.83),
			Vector3(x, 0.134, 0.83), Vector3(x, 0.134, -0.81), TRIM, Vector3.RIGHT * side)


func _compact_lower_paint(z: float, body: Color, sand: Color) -> Color:
	# Warm factory lower door pressing, easing back to the car's paint
	# across the existing wheel-arch stations. The end caps stay body color.
	var front_return := smoothstep(-1.50, -0.89, z)
	var rear_return := 1.0 - smoothstep(0.71, 1.47, z)
	var tint := body.lerp(sand, 0.79 * front_return * rear_return)
	# Alpha is the existing brake-lens mask, not part of the paint finish.
	tint.a = body.a
	return tint


func _compact_sill(sections: PackedVector3Array) -> void:
	# The compact's folded lower body sits below the door face, instead
	# of ending at the same high cutaway as a work van. Taper well before
	# the wheel openings and keep the fold inboard of the original skin.
	var stations := PackedFloat32Array([-0.81, -0.62, 0.62, 0.81])
	var drop := PackedFloat32Array([0.0, 0.135, 0.135, 0.0])
	var floor_edges: Array[PackedVector3Array] = []
	for side: float in [-1.0, 1.0]:
		var upper := PackedVector3Array()
		var lower := PackedVector3Array()
		var outward := Vector3.RIGHT * side
		for station in stations.size():
			var z := stations[station]
			var edge := _lower_edge(_profile(sections, z), z, side)
			upper.append(edge)
			lower.append(edge - Vector3.UP * drop[station] - outward * (0.273 * drop[station]))
		for i in range(stations.size() - 1):
			var top_a := _compact_lower_paint(upper[i].z, _rocker_dust(upper[i], _paint.darkened(0.11)),
				_rocker_dust(upper[i], Color("#9d8b73")))
			var top_b := _compact_lower_paint(upper[i + 1].z, _rocker_dust(upper[i + 1], _paint.darkened(0.11)),
				_rocker_dust(upper[i + 1], Color("#9d8b73")))
			var mid := top_a.lerp(top_b, 0.5)
			_triangle(upper[i], upper[i + 1], lower[i + 1], mid, outward,
				Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV, mid.darkened(0.27))
			_triangle(lower[i + 1], lower[i], upper[i], mid.darkened(0.27), outward,
				Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV, mid)
		floor_edges.append(lower)
	for i in range(stations.size() - 1):
		_quad(floor_edges[0][i], floor_edges[1][i], floor_edges[1][i + 1], floor_edges[0][i + 1],
			TRIM, Vector3.DOWN)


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


func _rocker_dust(point: Vector3, lower_color: Color) -> Color:
	# A muted road-dust tone low on the rocker. Fade toward both the belt
	# and the nose/tail joins; leave the rims, rub strip and lenses clean.
	var ground := 1.0 - smoothstep(-0.265, -0.13, point.y)
	var panel := 1.0 - smoothstep(1.38, 1.73, absf(point.z))
	var arch_distance := absf(absf(point.z) - 1.2)
	var spray := 1.0 - smoothstep(0.26, 0.78, arch_distance)
	var dust := lower_color.darkened(0.21).lerp(Color("#77684f"), 0.45)
	return lower_color.lerp(dust, ground * panel * (0.43 + spray * 0.22))


func _utility_cowl(z: float) -> float:
	# Bring the metal panel up to the van's forward windshield seal.
	return 0.014 * smoothstep(-1.55, -1.31, z) * (1.0 - smoothstep(-1.31, -1.02, z))


func _sedan_hood_quad(a: Vector3, b: Vector3, center_a: Vector3, center_b: Vector3, nose: float) -> void:
	# Lift the hood center only. The dark stamped fold is in the same atlas
	# as the door lines; both retain the stock silhouette and mesh budget.
	center_a.y += 0.038 * _hood_crown(a.z, nose)
	center_b.y += 0.038 * _hood_crown(b.z, nose)
	var points: Array[Vector3] = [a, b, center_b, center_a]
	var tint := _paint.lightened(0.062)
	var tones := PackedColorArray([tint, tint, tint, tint])
	var uv := PackedVector2Array([Glass.hood_texcoord(a.z, 0.0), Glass.hood_texcoord(b.z, 0.0),
		Glass.hood_texcoord(b.z, 1.0), Glass.hood_texcoord(a.z, 1.0)])
	_surface.set_uv2(SEDAN_BONNET_TAG)
	_tinted_quad(points, tones, Vector3.UP, uv)
	_surface.set_uv2(SHELL_TAG)


func _delivery_bonnet(a: Vector3, b: Vector3, ca: Vector3, cb: Vector3, nose: float) -> void:
	# On the short delivery bonnet lift the middle of the panel and roll
	# the paint back into the shoulders. The nose seam and windshield sill
	# keep their old positions, and these are the original two triangles.
	var rise_a := smoothstep(nose, nose + 0.18, a.z) * (1.0 - smoothstep(-1.56, -1.38, a.z))
	var rise_b := smoothstep(nose, nose + 0.18, b.z) * (1.0 - smoothstep(-1.56, -1.38, b.z))
	ca.y += 0.034 * rise_a
	cb.y += 0.034 * rise_b
	var stock := _paint.lightened(0.062)
	_surface.set_uv2(PAINT_TAG)
	_tinted_quad([a, b, cb, ca], PackedColorArray([
		stock.lerp(_paint.darkened(0.12), rise_a), stock.lerp(_paint.darkened(0.12), rise_b),
		stock.lerp(_paint.lightened(0.17), rise_b), stock.lerp(_paint.lightened(0.17), rise_a)]), Vector3.UP)
	_surface.set_uv2(SHELL_TAG)


# A broad pressed bonnet, not a flat panel or the sedan's stamped V.
# The sculpted center dies into the original front edge and glass sill.
func _estate_bonnet(a: Vector3, b: Vector3, ca: Vector3, cb: Vector3, nose: float) -> void:
	var fa := _hood_crown(a.z, nose)
	var fb := _hood_crown(b.z, nose)
	var knee_a := a.lerp(ca, 0.25) + Vector3.UP * (0.038 * fa)
	var knee_b := b.lerp(cb, 0.25) + Vector3.UP * (0.038 * fb)
	ca.y += 0.049 * fa
	cb.y += 0.049 * fb
	var edge := _paint.darkened(0.10)
	var shoulder := _paint.lightened(0.034)
	var crown := _paint.lightened(0.095)
	var side := signf(a.x)
	var na := _estate_bonnet_normal(a.z, nose, side * 0.22, fa)
	var nb := _estate_bonnet_normal(b.z, nose, side * 0.22, fb)
	var nka := _estate_bonnet_normal(a.z, nose, side * 0.095, fa)
	var nkb := _estate_bonnet_normal(b.z, nose, side * 0.095, fb)
	var nca := _estate_bonnet_normal(a.z, nose, 0.0, fa)
	var ncb := _estate_bonnet_normal(b.z, nose, 0.0, fb)
	_surface.set_uv2(PAINT_TAG)
	_tinted_quad([a, b, knee_b, knee_a], PackedColorArray([edge, edge, shoulder, shoulder]), Vector3.UP,
		PackedVector2Array(), PackedVector3Array([na, nb, nkb, nka]))
	_tinted_quad([knee_a, knee_b, cb, ca], PackedColorArray([shoulder, shoulder, crown, crown]), Vector3.UP,
		PackedVector2Array(), PackedVector3Array([nka, nkb, ncb, nca]))
	_surface.set_uv2(SHELL_TAG)


func _estate_bonnet_normal(z: float, nose: float, outward: float, crown: float) -> Vector3:
	# Keep the stock pressing and seams in place; turn the light over one
	# continuous sheet rather than across the mesh's individual triangles.
	var rise := (_hood_crown(z + 0.01, nose) - _hood_crown(z - 0.01, nose)) / 0.02
	var slope := lerpf(0.066, 0.29, 1.0 - smoothstep(nose + 0.07, nose + 0.32, z))
	return Vector3(outward * (0.12 + 0.88 * crown), 1.0, -slope - 0.040 * rise).normalized()


func _hood_crown(z: float, nose: float) -> float:
	return smoothstep(nose, nose + 0.24, z) * (1.0 - smoothstep(-1.31, -1.08, z))


func _shoulder_weight(z: float, nose: float, tail: float) -> float:
	return smoothstep(nose, nose + 0.55, z) * (1.0 - smoothstep(tail - 0.42, tail, z))


func _shoulder_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		outward: Vector3, tint: Vector2, hatch: bool, door_skin: bool) -> void:
	# Bake a restrained body highlight onto the same shell, instead of
	# adding a stripe or another material pass to each passing car.
	_surface.set_uv2(PAINT_TAG)
	_tinted_quad([a, b, c, d],
		PackedColorArray([_paint, _paint, _paint.lightened(tint.y), _paint.lightened(tint.x)]), outward,
		_door_uvs([a, b, c, d], hatch) if door_skin else PackedVector2Array())
	_surface.set_uv2(SHELL_TAG)


func _door_uvs(vertices: Array[Vector3], hatch: bool) -> PackedVector2Array:
	var coordinates := PackedVector2Array()
	for point in vertices:
		coordinates.append(Glass.door_texcoord(point, hatch))
	return coordinates


func _wagon_door_uvs(vertices: Array[Vector3]) -> PackedVector2Array:
	# Reuse the two-door tile, aligning its center and rear lines with the
	# wagon's B and C pillars. Leave all geometry, normals and paint alone.
	var coordinates := PackedVector2Array()
	for point in vertices:
		var uv := Vector2(0.50 + 0.4774 * (point.z - 0.0588), (0.277 - point.y) / 0.552)
		coordinates.append((Vector2(73.0, 101.0) + uv.clamp(Vector2.ZERO, Vector2.ONE)
			* Vector2(50.0, 22.0)) / 128.0)
	return coordinates


func _tinted_quad(vertices: Array[Vector3], tone: PackedColorArray, outward: Vector3,
		coords := PackedVector2Array(), normals := PackedVector3Array()) -> void:
	for indices in [[0, 1, 2], [0, 2, 3]]:
		var normal: Vector3 = (vertices[indices[2]] - vertices[indices[0]]).cross(vertices[indices[1]] - vertices[indices[0]])
		var facing := normal.dot(outward) >= 0.0
		normal = normal.normalized() * (1.0 if facing else -1.0)
		for i in (indices if facing else [indices[0], indices[2], indices[1]]):
			_surface.set_color(tone[i])
			_surface.set_normal(normals[i] if not normals.is_empty() else normal)
			_surface.set_uv(coords[i] if not coords.is_empty() else Glass.SOLID_UV)
			_surface.add_vertex(vertices[i])


func _profile(sections: PackedVector3Array, z: float) -> Vector2:
	for i in range(sections.size() - 1):
		var a := sections[i]
		var b := sections[i + 1]
		if z <= b.x + 0.0001:
			var at := clampf(inverse_lerp(a.x, b.x, z), 0.0, 1.0)
			return Vector2(lerpf(a.y, b.y, at), lerpf(a.z, b.z, at))
	return Vector2(sections[-1].y, sections[-1].z)


func _lower_edge(at: Vector2, z: float, side: float) -> Vector3:
	var rise := -0.275
	for axle in AXLES:
		var span := absf(z - axle) / ARCH_RADIUS
		if span < 0.999:
			rise = maxf(rise, HUB_Y + ARCH_RADIUS * sqrt(maxf(0.0, 1.0 - span * span)))
	var inward := 0.049 if rise < -0.242 else 0.028
	return Vector3((at.x - inward) * side, rise, z)


func _delivery_cabin(cap_paint: Color) -> void:
	# A short commercial body on the hatchback floor and wheelbase.
	# The cabin and empty panel quarters share the ambient material.
	var deck := 0.264
	# Put the upright work cab over more of the front wheel, not behind
	# the same long bonnet as a passenger hatchback. Keep the cargo box.
	var sill := PackedVector3Array([
		Vector3(-0.744, 0.250, -1.305), Vector3(0.744, 0.250, -1.305),
		Vector3(0.747, deck, 1.77), Vector3(-0.747, deck, 1.77)])
	var eave := PackedVector3Array([
		Vector3(-0.670, 0.860, -0.70), Vector3(0.670, 0.860, -0.70),
		Vector3(0.690, 0.860, 1.72), Vector3(-0.690, 0.860, 1.72)])
	var roof := PackedVector3Array([
		Vector3(-0.590, 0.924, -0.60), Vector3(0.590, 0.924, -0.60),
		Vector3(0.610, 0.924, 1.61), Vector3(-0.610, 0.924, 1.61)])
	_paint_quad(roof[0], roof[1], roof[2], roof[3], cap_paint.lightened(0.125), Vector3.UP)
	for edge in 4:
		var next := (edge + 1) % 4
		var outward := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][edge] as Vector3
		var return_normal := (outward + Vector3.UP).normalized()
		var coat := cap_paint.lightened(0.086)
		_delivery_roof_return(eave[edge], eave[next], roof[next], coat, return_normal, edge % 2 == 1)
		_delivery_roof_return(eave[edge], roof[next], roof[edge], coat, return_normal, edge % 2 == 1)
		var a := sill[edge]
		var b := sill[next]
		var c := eave[next]
		var d := eave[edge]
		if edge == 0:
			_window(a, b, c, d, outward, 0.085, Glass.Pane.FRONT, false, Vector2(-1.0, -1.0), 0, cap_paint, 0, true)
			# Paired parked wipers near the cowl, not over the driver's sightline.
			for pivot_x: float in [-0.225, 0.330]:
				_front_wiper_strip(Vector2(pivot_x, 0.402), Vector2(pivot_x - 0.105, 0.505),
					0.028, Vector2(a.y, a.z), Vector2(d.y, d.z), 0.011, Color("#454c44"))
				_front_wiper_strip(Vector2(pivot_x - 0.355, 0.523), Vector2(pivot_x + 0.036, 0.492),
					0.023, Vector2(a.y, a.z), Vector2(d.y, d.z), 0.014, Color("#2e3531"))
		elif edge % 2 == 1:
			# A single framed door window, then fully opaque cargo panels.
			var low_front := a if edge == 1 else b
			var low_rear := b if edge == 1 else a
			var high_front := d if edge == 1 else c
			var high_rear := c if edge == 1 else d
			var side := signf(low_front.x)
			var door_end := Vector3(0.744 * side, deck, -1.02).lerp(low_rear, 0.43)
			var pillar_end := Vector3(0.670 * side, high_front.y, -0.52).lerp(high_rear, 0.40)
			_window(low_front, door_end, pillar_end, high_front, outward, 0.10,
				Glass.Pane.SIDE_FRONT, edge == 3, Vector2(-1.0, -1.0), 0, cap_paint)
			_cargo_panel(door_end, low_rear, high_rear, pillar_end, outward, cap_paint)
		else:
			# Rear barn doors and a central dark shut line at the same surface.
			var low0 := a.lerp(b, 0.494)
			var low1 := a.lerp(b, 0.506)
			var high0 := d.lerp(c, 0.494)
			var high1 := d.lerp(c, 0.506)
			_cargo_leaf(a, low0, high0, d, outward, cap_paint)
			_cargo_leaf(low1, b, c, high1, outward, cap_paint)
			_quad(low0, low1, high1, high0, TRIM, outward)
			# The right cargo leaf gets a single horizontal stamped-steel
			# latch with a raised lever. It is fixed to the sprung shell.
			var latch_low := low0.lerp(high0, 0.26)
			var latch_high := low0.lerp(high0, 0.365)
			var right := (a - b).normalized()
			var latch_in := right * 0.105
			var latch_out := right * 0.311
			var mount := outward * 0.013
			_quad(latch_low + latch_in + mount, latch_low + latch_out + mount,
				latch_high + latch_out + mount, latch_high + latch_in + mount,
				Color("#4c4a43"), outward)
			var bevel := outward * 0.031
			var lever_low := latch_low.lerp(latch_high, 0.44)
			var lever_high := latch_low.lerp(latch_high, 0.82)
			_quad(lever_low + right * 0.137 + bevel, lever_low + right * 0.284 + bevel,
				lever_high + right * 0.284 + bevel, lever_high + right * 0.137 + bevel,
				Color("#989386"), outward)

			_delivery_door_hinges(a, low0, high0, d, outward)
			_delivery_door_hinges(b, low1, high1, c, outward)


func _delivery_door_hinges(outer_sill: Vector3, inner_sill: Vector3, inner_top: Vector3,
		outer_top: Vector3, out: Vector3) -> void:
	# Four fixed steel knuckles reveal how the two doors open.
	# Keep their steel backs inside the outer rear body and away from glass or lamps.
	for height in [0.115, 0.735]:
		var foot := outer_sill.lerp(outer_top, height)
		var head := outer_sill.lerp(outer_top, height + 0.078)
		var foot_inner := inner_sill.lerp(inner_top, height)
		var head_inner := inner_sill.lerp(inner_top, height + 0.078)
		# The lower knuckles sit inboard of the tall rear lamp faces.
		var outer_shift := 0.22 if height < 0.5 else 0.025
		var inner_shift := 0.36 if height < 0.5 else 0.167
		var a := foot.lerp(foot_inner, outer_shift) + out * 0.010
		var b := foot.lerp(foot_inner, inner_shift) + out * 0.010
		var c := head.lerp(head_inner, inner_shift) + out * 0.010
		var d := head.lerp(head_inner, outer_shift) + out * 0.010
		_quad(a, b, c, d, Color("#404943"), out)
		var crown := out * 0.006
		_tinted_quad([a.lerp(b, 0.16).lerp(d.lerp(c, 0.16), 0.42) + crown,
			a.lerp(b, 0.82).lerp(d.lerp(c, 0.82), 0.42) + crown,
			d.lerp(c, 0.82).lerp(a.lerp(b, 0.82), 0.12) + crown,
			d.lerp(c, 0.16).lerp(a.lerp(b, 0.16), 0.12) + crown],
			PackedColorArray([Color("#535c54"), Color("#535c54"), Color("#8a8b76"), Color("#8a8b76")]), out)


func _front_wiper_strip(from: Vector2, to: Vector2, width: float,
		rail: Vector2, eave: Vector2, proud: float, tone: Color) -> void:
	var edge := (to - from).normalized().orthogonal() * width * 0.5
	var points: Array[Vector3] = []
	for point: Vector2 in [from - edge, to - edge, to + edge, from + edge]:
		var depth := lerpf(rail.y, eave.y, inverse_lerp(rail.x, eave.x, point.y))
		points.append(Vector3(point.x, point.y, depth - proud))
	_quad(points[0], points[1], points[2], points[3], tone, Vector3.FORWARD)


func _delivery_roof_return(a: Vector3, b: Vector3, c: Vector3, coat: Color, outward: Vector3, folded_eave: bool) -> void:
	# Keep the original eave and shadow geometry. Only the pressed steel
	# shoulder leans toward the roof normal along the upper edge.
	var normal := (c - a).cross(b - a).normalized()
	var forward := normal.dot(outward) >= 0.0
	if not forward:
		normal = -normal
	var upper := normal.lerp(Vector3.UP, 0.72).normalized()
	for point: Vector3 in ([a, b, c] if forward else [a, c, b]):
		# The downturned steel edge sits in its own shadow; the roof lip
		# keeps the original dusty ivory. No trim mesh or silhouette changes.
		_surface.set_color(coat.lerp(Color("#626b5b"), 0.63) if folded_eave and point.y < 0.9 else coat)
		_surface.set_normal(upper if point.y > 0.9 else normal)
		_surface.set_uv(Glass.SOLID_UV)
		_surface.add_vertex(point)


func _cargo_leaf(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, cap_paint: Color) -> void:
	# Two blank steel cargo flanks remain; only the rear leaves have an
	# inset sight panel above the load. Retain 14 triangles per leaf and
	# the original opaque material. The tint is painted, not live glass.
	var base_a := a.lerp(d, 0.16)
	var base_b := b.lerp(c, 0.16)
	var step_a := a.lerp(d, 0.23)
	var step_b := b.lerp(c, 0.23)
	var inset := -outward * 0.009
	var low_a := step_a.lerp(step_b, 0.17) + inset
	var low_b := step_b.lerp(step_a, 0.17) + inset
	var top_a := d.lerp(c, 0.17).lerp(a.lerp(b, 0.17), 0.17) + inset
	var top_b := c.lerp(d, 0.17).lerp(b.lerp(a, 0.17), 0.17) + inset
	var split_a := low_a.lerp(top_a, 0.28)
	var split_b := low_b.lerp(top_b, 0.28)
	_quad(a, b, base_b, base_a, cap_paint, outward)
	_quad(base_a, base_b, step_b, step_a, TRIM, outward)
	# A broader stamped flange reads at walking distance. Shade into the
	# pressed panel without changing the cargo shell, glass, lights or latch.
	var inner_return := cap_paint.lerp(Color("#596659"), 0.48)
	_tinted_quad([step_b, c, top_b, low_b],
		PackedColorArray([cap_paint, cap_paint, inner_return, inner_return]), outward)
	_tinted_quad([c, d, top_a, top_b],
		PackedColorArray([cap_paint, cap_paint, inner_return, inner_return]), outward)
	_tinted_quad([d, step_a, low_a, top_a],
		PackedColorArray([cap_paint, cap_paint, inner_return, inner_return]), outward)
	var panel_paint := _paint.lerp(Color("#bab29c"), 0.69)
	_tinted_quad([low_a, low_b, split_b, split_a],
		PackedColorArray([panel_paint.darkened(0.18), panel_paint.darkened(0.18), panel_paint, panel_paint]), outward)
	var pane_uv := PackedVector2Array()
	for corner in [Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(0.0, 0.0)]:
		pane_uv.append(Glass.delivery_gasket_texcoord(corner))
	_tinted_quad([split_a, split_b, top_b, top_a],
		PackedColorArray([Glass.DARK_GLASS, Glass.DARK_GLASS, Glass.SKY_GLASS.darkened(0.15),
			Glass.SKY_GLASS.darkened(0.15)]), outward, pane_uv)


func _cargo_panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3, cap_paint: Color) -> void:
	# Stamped inset and wide dark rub strip; still one opaque paint surface.
	var strip_base_a := a.lerp(d, 0.16)
	var strip_base_b := b.lerp(c, 0.16)
	var strip_top_a := a.lerp(d, 0.23)
	var strip_top_b := b.lerp(c, 0.23)
	var rim_a := a.lerp(b, 0.08).lerp(d.lerp(c, 0.08), 0.36)
	var rim_b := b.lerp(a, 0.08).lerp(c.lerp(d, 0.08), 0.36)
	var rim_c := c.lerp(d, 0.08).lerp(b.lerp(a, 0.08), 0.17)
	var rim_d := d.lerp(c, 0.08).lerp(a.lerp(b, 0.08), 0.17)
	# A deeper draw at the head of the steel stamping catches the
	# overhead light; the flat parcel panel keeps the original slope.
	# The outer sill, pillars, silhouette and one batch stay intact.
	var inset := -outward * 0.031
	rim_c += (rim_b - rim_c) * 0.115
	rim_d += (rim_a - rim_d) * 0.115
	_quad(a, b, strip_base_b, strip_base_a, cap_paint, outward)
	# Make the long sliding-door protector read as rubber with a satin
	# upper lip rather than a painted line. The pressed fascia, freight
	# sign and latch keep their own shape and finish.
	var rail_foot := Color("#353831")
	var rail_lip := Color("#77776a")
	_tinted_quad([strip_base_a, strip_base_b, strip_top_b, strip_top_a],
		PackedColorArray([rail_foot, rail_foot, rail_lip, rail_lip]), outward)
	_quad(strip_top_a, strip_top_b, rim_b + inset, rim_a + inset, cap_paint.lightened(0.06), outward)
	_quad(strip_top_b, c, rim_c + inset, rim_b + inset, cap_paint, outward)
	_quad(c, d, rim_d + inset, rim_c + inset, cap_paint.darkened(0.225), outward)
	_quad(d, strip_top_a, rim_a + inset, rim_d + inset, cap_paint, outward)
	# A softly faded solid panel gives the work van a two-tone flank.
	# Leave the barn doors, jambs, rubber strip and metal relief alone.
	var panel := _paint.darkened(0.055)
	if absf(outward.x) > 0.9:
		panel = _paint.lerp(Color("#b9b2a2"), 0.63)
	elif outward.z > 0.9:
		# The pressed rear door panels sit in a body-coloured frame.
		# Use the same faded cargo finish, with the door split intact.
		panel = _paint.lerp(Color("#bab29c"), 0.69)
	_quad(rim_a + inset, rim_b + inset, rim_c + inset, rim_d + inset, panel, outward)
	if absf(outward.x) > 0.9:
		_slider_guide(rim_d + inset, rim_c + inset, d, c, outward)
	if absf(outward.x) > 0.9:
		# A recessed latch at the forward end of the sliding cargo door
		# sits below the freight mark, on the same opaque sprung shell.
		var left := 0.115
		var right := 0.315
		var low_a := strip_top_a.lerp(strip_top_b, left)
		var low_b := strip_top_a.lerp(strip_top_b, right)
		var high_a := (rim_a + inset).lerp(rim_b + inset, left)
		var high_b := (rim_a + inset).lerp(rim_b + inset, right)
		var base := outward * 0.004
		var bottom_left := low_a.lerp(high_a, 0.14)
		var bottom_right := low_b.lerp(high_b, 0.14)
		var top_right := low_b.lerp(high_b, 0.79)
		var top_left := low_a.lerp(high_a, 0.79)
		_quad(bottom_left + base, bottom_right + base, top_right + base, top_left + base,
			Color("#494a40"), outward)
		var lever := outward * 0.009
		var lb := bottom_left.lerp(bottom_right, 0.12)
		var rb := bottom_right.lerp(bottom_left, 0.23)
		var lt := top_left.lerp(top_right, 0.12)
		var rt := top_right.lerp(top_left, 0.23)
		_triangle(lb.lerp(lt, 0.43) + lever, rb.lerp(rt, 0.43) + lever,
			lb.lerp(lt, 0.80).lerp(rb.lerp(rt, 0.80), 0.43) + lever,
			Color("#878477"), outward)


# The upper stamped flange carries the cargo door guide above the freight
# badge. A dark channel and low metal lip follow the existing side rake.
func _slider_guide(inner_front: Vector3, inner_rear: Vector3, outer_front: Vector3,
		outer_rear: Vector3, outward: Vector3) -> void:
	var lip_front := inner_front.lerp(inner_rear, 0.47)
	var lip_rear := inner_front.lerp(inner_rear, 0.93)
	var flange_front := outer_front.lerp(outer_rear, 0.47)
	var flange_rear := outer_front.lerp(outer_rear, 0.93)
	var bias := outward * 0.003
	var floor_front := lip_front.lerp(flange_front, 0.11) + bias
	var floor_rear := lip_rear.lerp(flange_rear, 0.24) + bias
	var seam_front := lip_front.lerp(flange_front, 0.27) + bias
	var seam_rear := lip_rear.lerp(flange_rear, 0.34) + bias
	var top_front := lip_front.lerp(flange_front, 0.48) + bias
	var top_rear := lip_rear.lerp(flange_rear, 0.46) + bias
	_tinted_quad([floor_front, floor_rear, seam_rear, seam_front],
		PackedColorArray([Color("#79796b"), Color("#79796b"), Color("#39403a"), Color("#39403a")]), outward)
	_tinted_quad([seam_front, seam_rear, top_rear, top_front],
		PackedColorArray([Color("#39403a"), Color("#39403a"), Color("#595d50"), Color("#595d50")]), outward)


func _greenhouse(hatch: bool, wagon: bool, parked_wagon := false) -> void:
	# Longer roof and upright hatch glass versus a low roof, raked back
	# light and exposed horizontal parcel deck on the notchback.
	var low_front := -1.08
	var low_rear := 1.84 if wagon else (1.724 if hatch else 1.29)
	var high_front := -0.66 if hatch else -0.58
	var high_rear := 1.59 if wagon else (1.34 if hatch else 0.74)
	var deck := 0.270 if hatch else 0.274
	var top := 0.717 if wagon else (0.739 if hatch else 0.665)
	var low_width := 0.734 if hatch else 0.764
	var top_width := 0.630 if hatch else 0.610
	var rear_deck := 0.233 if hatch and not wagon else deck
	var lower := PackedVector3Array([Vector3(-low_width, deck, low_front), Vector3(low_width, deck, low_front),
		Vector3(low_width, rear_deck, low_rear), Vector3(-low_width, rear_deck, low_rear)])
	var upper := PackedVector3Array([Vector3(-top_width, top, high_front), Vector3(top_width, top, high_front),
		Vector3(top_width, top, high_rear), Vector3(-top_width, top, high_rear)])
	if wagon:
		_wagon_roof_skin(upper)
	elif hatch:
		_hatch_roof_skin(upper)
	else:
		_sedan_roof_skin(upper)
	for edge in 4:
		var next := (edge + 1) % 4
		var outward := [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT][edge] as Vector3
		var a := lower[edge]
		var b := lower[next]
		var c := upper[next]
		var d := upper[edge]
		var side := edge % 2 == 1
		if side and wagon:
			# The wagon has a separate cargo pane behind its back door.
			# Draw in front-to-back order on both flanks, with mirrored UVs.
			var f0 := a if edge == 1 else b
			var f1 := d if edge == 1 else c
			var r0 := b if edge == 1 else a
			var r1 := c if edge == 1 else d
			var splits := PackedFloat32Array([0.0, 0.39, 0.72, 1.0])
			for window in 3:
				var u := splits[window]
				var v := splits[window + 1]
				var treatment := Glass.Pane.SIDE_FRONT if window == 0 else Glass.Pane.SIDE_REAR
				# Set the fixed cargo glazing into a rubber mounting ring. The
				# two passenger windows retain their painted pillars.
				var frame := Color("#514940").lerp(_paint, 0.14) if parked_wagon and window == 2 else Color.TRANSPARENT
				# The estate gets a slimmer leading pillar, not a wider door cut.
				var margins := Vector2(0.049, 0.085) if parked_wagon and window == 0 else Vector2(-1.0, -1.0)
				_window(f0.lerp(r0, u), f0.lerp(r0, v), f1.lerp(r1, v), f1.lerp(r1, u),
					outward, 0.085 if window < 2 else 0.12, treatment, edge == 3, margins, 0, frame)
		elif side:
			var split := 0.52 if edge == 1 else 0.48
			var first := Glass.Pane.SIDE_FRONT if edge == 1 else Glass.Pane.SIDE_REAR
			var second := Glass.Pane.SIDE_REAR if edge == 1 else Glass.Pane.SIDE_FRONT
			# Only the compact's shared center post narrows. The end posts
			# and all roof/sill markers stay at their original vertices.
			var split_first := Vector2(0.08, 0.046) if hatch else Vector2(-1.0, -1.0)
			var split_second := Vector2(0.043, 0.09) if hatch else Vector2(-1.0, -1.0)
			var mid := a.lerp(b, split)
			if hatch:
				# Leave the original B post and front door joint in place.
				var old_a := Vector3(a.x, deck, 1.61) if edge == 3 else a
				var old_b := Vector3(b.x, deck, 1.61) if edge == 1 else b
				mid = old_a.lerp(old_b, split)
			_window(a, mid, d.lerp(c, split), d, outward, 0.08, first, edge == 3, split_first,
				-1 if hatch and edge == 3 else 0, Color.TRANSPARENT, 1 if hatch else 0)
			_window(mid, b, c, d.lerp(c, split), outward, 0.09, second, edge == 3, split_second,
				1 if hatch and edge == 1 else 0, Color.TRANSPARENT, -1 if hatch else 0)
		else:
			# Seat the sedan's raked backlight in a charcoal rubber seal.
			# Keep the deck outline, glass shape and its baked pane treatment.
			var seal := Color("#414748").lerp(_paint, 0.15) if edge == 2 and not hatch and not wagon else Color.TRANSPARENT
			# Keep the outer steel profile and roof, but bring the estate's
			# windscreen closer to its corners along the original plane.
			var inset := 0.055 if parked_wagon and edge == 0 else 0.087
			_window(a, b, c, d, outward, inset, Glass.Pane.REAR if edge == 2 else Glass.Pane.FRONT,
				false, Vector2(-1.0, -1.0), 2 if hatch and not wagon and edge == 2 else 0, seal)
			if hatch and not wagon and edge == 2:
				_compact_rear_wiper(a, d)
			if parked_wagon and edge == 2:
				_estate_rear_wiper(a, d)
			if parked_wagon and edge == 0:
				_estate_cowl_wipers(a, d)
			if not hatch and not wagon and edge == 0:
				_sedan_cowl_wipers(a, d)


func _estate_cowl_wipers(sill: Vector3, header: Vector3) -> void:
	# Two long parked blades follow the estate's broad lower windscreen.
	# Add them to the original opaque mesh, not to the collision or glass.
	var low := Vector2(sill.y, sill.z)
	var high := Vector2(header.y, header.z)
	for pivot: float in [-0.275, 0.310]:
		_front_wiper_strip(Vector2(pivot, 0.310), Vector2(pivot - 0.115, 0.384), 0.027,
			low, high, 0.008, Color("#424740"))
		_front_wiper_strip(Vector2(pivot - 0.281, 0.395), Vector2(pivot + 0.095, 0.366), 0.035,
			low, high, 0.010, Color("#252b26"))


func _sedan_cowl_wipers(sill: Vector3, header: Vector3) -> void:
	# Two low parked blades follow the sedan's raked glass, close to
	# the cowl and well below the top of the painted cabin.
	var low := Vector2(sill.y, sill.z)
	var high := Vector2(header.y, header.z)
	for x: float in [-0.248, 0.353]:
		_front_wiper_strip(Vector2(x, 0.321), Vector2(x - 0.095, 0.398), 0.018,
			low, high, 0.005, Color("#494d45"))
		_front_wiper_strip(Vector2(x - 0.325, 0.408), Vector2(x + 0.052, 0.382), 0.027,
			low, high, 0.0075, Color("#252b28"))


func _compact_rear_wiper(bottom: Vector3, top: Vector3) -> void:
	# Match the compact rear window's shortened lower edge and retained
	# top gasket. The matte blade stays low, within the existing glass.
	var lower := bottom.lerp(top, 0.20)
	var upper := top.lerp(Vector3(top.x, 0.270, 1.61), 0.09)
	var rail := Vector2(lower.y, lower.z)
	var gasket := Vector2(upper.y, upper.z)
	var offset := Vector2(-0.095, 0.004)
	_compact_wiper_strip(Vector2(0.270, 0.330), Vector2(0.057, 0.414), 0.024,
		rail, gasket, 0.008, Color("#333832"))
	_compact_wiper_strip(Vector2(-0.282, 0.393), Vector2(0.205, 0.425), 0.028,
		rail, gasket, 0.010, Color("#252c29"))
	_compact_wiper_strip(Vector2(-0.169, 0.407) + offset, Vector2(0.252, 0.435) + offset, 0.006,
		rail, gasket, 0.012, Color("#585d54"))


func _estate_rear_wiper(bottom: Vector3, top: Vector3) -> void:
	# The parked long-roof car has one low rear blade across the liftgate.
	# Stay inside the glass and original body envelope, with no fixture node.
	var rail := Vector2(bottom.y, bottom.z)
	var gasket := Vector2(top.y, top.z)
	_compact_wiper_strip(Vector2(0.267, 0.329), Vector2(0.128, 0.433), 0.027,
		rail, gasket, 0.008, Color("#4b4a43"))
	_compact_wiper_strip(Vector2(-0.345, 0.417), Vector2(0.193, 0.436), 0.034,
		rail, gasket, 0.010, Color("#272b28"))


func _compact_wiper_strip(a: Vector2, b: Vector2, width: float, rail: Vector2, gasket: Vector2,
		proud: float, tone: Color) -> void:
	var edge := (b - a).normalized().orthogonal() * width * 0.5
	var points: Array[Vector3] = []
	for v: Vector2 in [a - edge, b - edge, b + edge, a + edge]:
		var z := lerpf(rail.y, gasket.y, inverse_lerp(rail.x, gasket.x, v.y))
		points.append(Vector3(v.x, v.y, z + proud))
	_quad(points[0], points[1], points[2], points[3], tone, Vector3.BACK)


func _hatch_roof_skin(upper: PackedVector3Array) -> void:
	# Round the compact's short roof into its existing glass and gutters.
	# Keep the terracotta body and the short roof distinct with a faded
	# oyster roof pressing. No glass seams or sheet-metal vertices move.
	var rows := PackedFloat32Array([0.0, 0.20, 0.70, 1.0])
	var lanes := PackedFloat32Array([0.0, 0.18, 0.50, 0.82, 1.0])
	var shoulders := PackedFloat32Array([0.0, 0.64, 1.0, 0.64, 0.0])
	var heights := PackedFloat32Array([0.0, 0.077, 0.083, 0.0])
	var points := PackedVector3Array()
	var tones := PackedColorArray()
	for i in rows.size():
		var left := upper[0].lerp(upper[3], rows[i])
		var right := upper[1].lerp(upper[2], rows[i])
		for j in lanes.size():
			var lift := heights[i] * shoulders[j]
			points.append(left.lerp(right, lanes[j]) + Vector3.UP * lift)
			var roof := _paint.lerp(Color("#ad9772"), 0.73)
			var crown := roof.lightened(0.043 + 0.072 * lift / 0.083)
			# Leave a rounded, dark painted return at the two rain gutters.
			# The silvered crown still meets the original front/rear headers.
			var gutter := 0.61 if (j == 0 or j == lanes.size() - 1) and i > 0 and i < rows.size() - 1 else 0.0
			tones.append(crown.lerp(roof.lerp(Color("#49453d"), 0.77), gutter))
	_smoothed_roof_panel(points, tones, rows.size(), lanes.size(), PAINT_TAG)


func _sedan_roof_skin(upper: PackedVector3Array) -> void:
	# A shallow curved pressing distinguishes the notchback's long cabin
	# without lifting its four glass seams or hiding the separate rear deck.
	var rows := PackedFloat32Array([0.0, 0.25, 0.72, 1.0])
	var lanes := PackedFloat32Array([0.0, 0.19, 0.50, 0.81, 1.0])
	var shoulders := PackedFloat32Array([0.0, 0.66, 1.0, 0.66, 0.0])
	var heights := PackedFloat32Array([0.0, 0.061, 0.053, 0.0])
	var points := PackedVector3Array()
	var tones := PackedColorArray()
	for row in rows.size():
		var left := upper[0].lerp(upper[3], rows[row])
		var right := upper[1].lerp(upper[2], rows[row])
		for lane in lanes.size():
			var lift := heights[row] * shoulders[lane]
			points.append(left.lerp(right, lanes[lane]) + Vector3.UP * lift)
			# Original charcoal hardtop finish over the unchanged pressed
			# steel crown. Keep the slate pillars and bonnet body-coloured.
			var roof_paint := _paint.lerp(Color("#424948"), 0.72)
			var wear := 0.036 * sin(PI * rows[row])
			tones.append(roof_paint.lightened(wear + 0.040 * lift / 0.061))
	_smoothed_roof_panel(points, tones, rows.size(), lanes.size(), SEDAN_ROOF_TAG)


func _smoothed_roof_panel(points: PackedVector3Array, tones: PackedColorArray,
		rows: int, lanes: int, paint_tag: Vector2) -> void:
	# Accumulate surface normals through the single opaque roof panel.
	var normals := PackedVector3Array()
	normals.resize(points.size())
	var faces: Array[Vector3i] = []
	for i in rows - 1:
		for j in lanes - 1:
			var k := i * lanes + j
			var n := k + lanes
			for face: Vector3i in [Vector3i(k, k + 1, n + 1), Vector3i(k, n + 1, n)]:
				var area := (points[face.z] - points[face.x]).cross(points[face.y] - points[face.x])
				if area.y < 0.0:
					face = Vector3i(face.x, face.z, face.y)
					area = -area
				faces.append(face)
				for vertex: int in [face.x, face.y, face.z]:
					normals[vertex] += area
	for i in normals.size():
		normals[i] = normals[i].normalized()
	_surface.set_uv2(paint_tag)
	for face in faces:
		for vertex: int in [face.x, face.y, face.z]:
			_surface.set_color(tones[vertex])
			_surface.set_normal(normals[vertex])
			_surface.set_uv(Glass.SOLID_UV)
			_surface.add_vertex(points[vertex])
	_surface.set_uv2(SHELL_TAG)


func _wagon_roof_skin(upper: PackedVector3Array) -> void:
	# A shallow pressing between the roof rails. Leave the glass seam and
	# the four roof edges exactly in their original places.
	var rows := PackedFloat32Array([0.0, 0.112, 0.884, 1.0])
	var lanes := PackedFloat32Array([0.0, 0.14, 0.5, 0.86, 1.0])
	var crown := PackedFloat32Array([0.0, 0.013, 0.028, 0.013, 0.0])
	var points := PackedVector3Array()
	var tones := PackedColorArray()
	for i in rows.size():
		var left := upper[0].lerp(upper[3], rows[i])
		var right := upper[1].lerp(upper[2], rows[i])
		for j in lanes.size():
			var lift := 0.0 if i == 0 or i == rows.size() - 1 else crown[j]
			points.append(left.lerp(right, lanes[j]) + Vector3.UP * lift)
			# Soft sky highlight across the raised pressing, not a roof stripe.
			tones.append(_paint.lightened(0.083 + 0.073 * lift / 0.028))
	for i in rows.size() - 1:
		for j in lanes.size() - 1:
			var k := i * lanes.size() + j
			var n := k + lanes.size()
			_tinted_quad([points[k], points[k + 1], points[n + 1], points[n]],
				PackedColorArray([tones[k], tones[k + 1], tones[n + 1], tones[n]]), Vector3.UP)


func _wagon_roof_bars() -> void:
	# Retain the original height, span and mounting footprints. Two low
	# feet now hold each carrier above the roof instead of a solid skirt.
	for side: float in [-1.0, 1.0]:
		var center := side * 0.41
		var outer := center + side * 0.032
		var inner := center - side * 0.022
		var base := 0.717
		var high := 0.762
		var bottom := 0.749
		var z0 := -0.22
		var z1 := 1.36
		var stops := PackedFloat32Array([z0, z0 + 0.13, z1 - 0.14, z1])
		var cap_front := z0 + 0.04
		var cap_rear := z1 - 0.04
		_tinted_quad([Vector3(inner, high, cap_front), Vector3(outer, high, cap_front),
			Vector3(outer, high, cap_rear), Vector3(inner, high, cap_rear)],
			PackedColorArray([TRIM, TRIM.lightened(0.13), TRIM.lightened(0.13), TRIM]), Vector3.UP)
		for face: float in [outer, inner]:
			var normal := Vector3.RIGHT * side * (1.0 if face == outer else -1.0)
			var edge := TRIM.darkened(0.1) if face == outer else TRIM
			for segment in 3:
				var lower := bottom if segment == 1 else base
				var upper_a := cap_front if segment == 0 else stops[segment]
				var upper_b := cap_rear if segment == 2 else stops[segment+1]
				_quad(Vector3(face, lower, stops[segment]), Vector3(face, lower, stops[segment+1]),
					Vector3(face, high, upper_b), Vector3(face, high, upper_a), edge, normal)
		_quad(Vector3(outer, base, z0), Vector3(inner, base, z0), Vector3(inner, high, cap_front),
			Vector3(outer, high, cap_front), TRIM, Vector3.FORWARD)
		_quad(Vector3(outer, base, z1), Vector3(inner, base, z1), Vector3(inner, high, cap_rear),
			Vector3(outer, high, cap_rear), TRIM, Vector3.BACK)
		_quad(Vector3(inner, bottom, stops[1]), Vector3(outer, bottom, stops[1]),
			Vector3(outer, bottom, stops[2]), Vector3(inner, bottom, stops[2]), TRIM.darkened(0.20), Vector3.DOWN)
		for end_zone: int in [1, 2]:
			var stop := stops[end_zone]
			_quad(Vector3(inner, base, stop), Vector3(outer, base, stop), Vector3(outer, bottom, stop),
				Vector3(inner, bottom, stop), TRIM.darkened(0.12), Vector3.BACK if end_zone == 1 else Vector3.FORWARD)


func _taxi_flank_marks(panel: Array[Vector3], outward: Vector3) -> void:
	# An original short black/brown taxi checker below the beltline.
	# Glue each clipped mark to the same sprung passenger shell; leave
	# the far ends, seals, door handles and road contact alone.
	var near := panel[0].z
	var far := panel[1].z
	if far <= -0.62 or near >= 0.68:
		return
	for block in 10:
		var start := -0.62 + float(block) * 0.13
		var finish := start + 0.124
		var a := maxf(start, near)
		var b := minf(finish, far)
		if b-a < 0.0005:
			continue
		var row := 0.012 if block % 2 == 0 else 0.057
		var lo_left := panel[0].lerp(panel[1], inverse_lerp(near, far, a))
		var lo_right := panel[0].lerp(panel[1], inverse_lerp(near, far, b))
		var hi_left := panel[3].lerp(panel[2], inverse_lerp(near, far, a))
		var hi_right := panel[3].lerp(panel[2], inverse_lerp(near, far, b))
		var offset := outward * 0.002
		_quad(lo_left.lerp(hi_left, inverse_lerp(lo_left.y,hi_left.y,row)) + offset,
			lo_right.lerp(hi_right, inverse_lerp(lo_right.y,hi_right.y,row)) + offset,
			lo_right.lerp(hi_right, inverse_lerp(lo_right.y,hi_right.y,row + 0.041)) + offset,
			lo_left.lerp(hi_left, inverse_lerp(lo_left.y,hi_left.y,row + 0.041)) + offset,
			Color("#564838"), outward)


func _taxi_lamp() -> void:
	# A low, removable sign on the sedan's original crown. It rides with
	# the existing sprung-shell vertex transform and adds no draw surface.
	var lo := 0.684
	var hi := 0.830
	var front := -0.232
	var rear := -0.040
	var half := 0.315
	var cap := 0.259
	var cream := Color("#ddd1ae")
	var rim := Color("#565242")
	_quad(Vector3(-half, lo, front), Vector3(half, lo, front), Vector3(cap, hi, front + 0.026),
		Vector3(-cap, hi, front + 0.026), cream, Vector3.FORWARD)
	_quad(Vector3(-half, lo, rear), Vector3(half, lo, rear), Vector3(cap, hi, rear - 0.026),
		Vector3(-cap, hi, rear - 0.026), cream.darkened(0.05), Vector3.BACK)
	_quad(Vector3(-cap, hi, front + 0.026), Vector3(cap, hi, front + 0.026),
		Vector3(cap, hi, rear - 0.026), Vector3(-cap, hi, rear - 0.026), cream, Vector3.UP)
	for side: float in [-1.0, 1.0]:
		_quad(Vector3(side * half, lo, front), Vector3(side * half, lo, rear),
			Vector3(side * cap, hi, rear - 0.026), Vector3(side * cap, hi, front + 0.026), rim, Vector3.RIGHT * side)
	for end: float in [-1.0, 1.0]:
		var z := front if end < 0.0 else rear
		var top := z - end * 0.026
		_taxi_glyph(z, top, end)


func _taxi_glyph(bottom_z: float, top_z: float, end: float) -> void:
	var strokes := [
		[Vector2(-.214, .784), Vector2(-.120, .784)], [Vector2(-.167, .784), Vector2(-.167, .722)],
		[Vector2(-.101, .723), Vector2(-.060, .784)], [Vector2(-.060, .784), Vector2(-.020, .723)],
		[Vector2(-.081, .749), Vector2(-.039, .749)],
		[Vector2(.012, .784), Vector2(.092, .723)], [Vector2(.092, .784), Vector2(.012, .723)],
		[Vector2(.142, .784), Vector2(.142, .723)]]
	for stroke: Array in strokes:
		var a: Vector2 = stroke[0]
		var b: Vector2 = stroke[1]
		var offset := (b - a).orthogonal().normalized() * 0.010
		var corners := [a + offset, b + offset, b - offset, a - offset]
		var vertices: Array[Vector3] = []
		for p: Vector2 in corners:
			vertices.append(Vector3(p.x * end, p.y, lerpf(bottom_z, top_z, (p.y - 0.684) / 0.146) + end * 0.0018))
		_quad(vertices[0], vertices[1], vertices[2], vertices[3], Color("#393931"), Vector3.BACK * end)


func _window(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		outward: Vector3, inset: float, pane: Glass.Pane, mirror := false,
		side_insets := Vector2(-1.0, -1.0), compact_aft := 0,
		frame_paint := Color.TRANSPARENT, compact_post_end := 0, delivery_cowl := false) -> void:
	var rim_paint := frame_paint if frame_paint.a > 0.0 else _paint
	var near_inset := inset if side_insets.x < 0.0 else side_insets.x
	var far_inset := inset if side_insets.y < 0.0 else side_insets.y
	var glass_sill := 0.245 if delivery_cowl else 0.12
	var lower_a := a.lerp(b, near_inset).lerp(d.lerp(c, near_inset), glass_sill)
	var lower_b := b.lerp(a, far_inset).lerp(c.lerp(d, far_inset), glass_sill)
	var upper_a := d.lerp(c, near_inset).lerp(a.lerp(b, near_inset), 0.09)
	var upper_b := c.lerp(d, far_inset).lerp(b.lerp(a, far_inset), 0.09)
	# Follow the aft deck with painted steel, not glass. Preserve the
	# center post ends of both side panes and the roof-side glass joints.
	if compact_aft == -1:
		var old_a := Vector3(a.x, 0.270, 1.61)
		# Keep the existing side pane and its dark window shading on
		# the same four vertices. Only the painted aft frame reaches down.
		lower_a = old_a.lerp(b, near_inset).lerp(d.lerp(c, near_inset), 0.12)
		upper_a = d.lerp(c, near_inset).lerp(old_a.lerp(b, near_inset), 0.09)
		lower_b = b.lerp(old_a, far_inset).lerp(c.lerp(d, far_inset), 0.12)
		upper_b = c.lerp(d, far_inset).lerp(b.lerp(old_a, far_inset), 0.09)
	elif compact_aft == 1:
		var old_b := Vector3(b.x, 0.270, 1.61)
		lower_b = old_b.lerp(a, far_inset).lerp(c.lerp(d, far_inset), 0.12)
		upper_b = c.lerp(d, far_inset).lerp(old_b.lerp(a, far_inset), 0.09)
		lower_a = a.lerp(old_b, near_inset).lerp(d.lerp(c, near_inset), 0.12)
		upper_a = d.lerp(c, near_inset).lerp(a.lerp(old_b, near_inset), 0.09)
	elif compact_aft == 2:
		lower_a = a.lerp(b, near_inset).lerp(d.lerp(c, near_inset), 0.20)
		lower_b = b.lerp(a, far_inset).lerp(c.lerp(d, far_inset), 0.20)
		# Preserve the original upper glass gasket as well as the roof.
		# The revised rake comes from the aft foot of the glass.
		var old_a := Vector3(a.x, 0.270, 1.61)
		var old_b := Vector3(b.x, 0.270, 1.61)
		upper_a = d.lerp(c, near_inset).lerp(old_a.lerp(old_b, near_inset), 0.09)
		upper_b = c.lerp(d, far_inset).lerp(old_b.lerp(old_a, far_inset), 0.09)
	# Shift only the ends that form the compact's shared B-post. Keep the
	# front/aft terminals, roof outline, glass treatment and original long
	# door cut. Vary only its longitudinal registration along its height.
	if compact_post_end < 0:
		a = _compact_post_point(a)
		d = _compact_post_point(d)
		lower_a = _compact_post_point(lower_a)
		upper_a = _compact_post_point(upper_a)
	elif compact_post_end > 0:
		b = _compact_post_point(b)
		c = _compact_post_point(c)
		lower_b = _compact_post_point(lower_b)
		upper_b = _compact_post_point(upper_b)
	if delivery_cowl:
		# Commercial cab: a body-coloured stamped cowl rises to the
		# dark glass joint while leaving the van's outer shell untouched.
		# The folded steel meets a muted rubber edge around the glass.
		# Keep the original eight frame triangles, opening, and glass UVs.
		var joint := rim_paint.lerp(Color("#343a34"), 0.67)
		var apron := rim_paint.darkened(0.09)
		var header := rim_paint.lightened(0.047)
		_tinted_quad([a, b, lower_b, lower_a], PackedColorArray([apron, apron, joint, joint]), outward)
		_tinted_quad([a, lower_a, upper_a, d], PackedColorArray([rim_paint, joint, joint, header]), outward)
		_tinted_quad([lower_b, b, c, upper_b], PackedColorArray([joint, rim_paint, header, joint]), outward)
		_tinted_quad([upper_a, upper_b, c, d], PackedColorArray([joint, joint, header, header]), outward)
	else:
		_quad(a, b, lower_b, lower_a, TRIM, outward)
		# The compact's shared center pillar is satin black. Its outer
		# pillars and glass opening keep their original paint and shape.
		var post_tone := Color("#414641").lerp(rim_paint, 0.17)
		_quad(a, lower_a, upper_a, d, post_tone if compact_post_end < 0 else rim_paint, outward)
		_quad(lower_b, b, c, upper_b, post_tone if compact_post_end > 0 else rim_paint, outward)
		_quad(upper_a, upper_b, c, d, rim_paint.lightened(0.047), outward)
	var ta := Glass.texcoord(pane, Vector2(0, 1), mirror)
	var tb := Glass.texcoord(pane, Vector2(1, 1), mirror)
	var tc := Glass.texcoord(pane, Vector2(1, 0), mirror)
	var td := Glass.texcoord(pane, Vector2(0, 0), mirror)
	if delivery_cowl:
		# A mild smoke-green tint under the windshield header fades
		# toward the clear lower glass. Keep the seats, wipers, local
		# normals and the two original triangles and texture coordinates.
		var upper_tint := Color("#bccec6")
		_tinted_quad([lower_a, lower_b, upper_b, upper_a],
			PackedColorArray([Color.WHITE, Color.WHITE, upper_tint, upper_tint]),
			outward, PackedVector2Array([ta, tb, tc, td]))
	else:
		_triangle(lower_a, lower_b, upper_b, Color.WHITE, outward, ta, tb, tc)
		_triangle(lower_a, upper_b, upper_a, Color.WHITE, outward, ta, tc, td)


func _compact_post_point(point: Vector3) -> Vector3:
	var sill_shift := lerpf(Glass.DOOR_SPAN.x, Glass.DOOR_SPAN.y, 0.89) - lerpf(-1.08, 1.61, 0.52)
	var height := inverse_lerp(0.270, 0.739, point.y)
	return point + Vector3.BACK * lerpf(sill_shift, 0.056, height)


func _fascia(hatch: bool, wagon: bool, delivery: bool, engraved_wagon: bool) -> void:
	var front := -1.866 if hatch else -1.936
	var rear := 1.826 if hatch else 1.936
	var lip := 0.719 if hatch else 0.752
	for end: float in [-1.0, 1.0]:
		var z := front if end < 0.0 else rear
		var forward := Vector3.BACK * end
		if not hatch and not wagon and end < 0.0:
			_sedan_bumper_front(z)
		elif not hatch and not wagon:
			_sedan_bumper_rear(z)
		elif delivery and end < 0.0:
			_delivery_bumper_front(z)
		elif delivery and end > 0.0:
			_delivery_rear_tread(z)
		elif hatch and end < 0.0:
			_hatch_bumper_front(z)
		elif hatch and end > 0.0:
			_hatch_rear_apron(z)
		elif wagon and end < 0.0:
			_estate_apron(z)
		elif engraved_wagon and end > 0.0:
			_estate_rear_apron(z)
		else:
			_flat_panel(-lip, lip, -0.157, -0.056, z + end * 0.020, TRIM, forward)
			_flat_panel(-lip * 0.97, lip * 0.97, -0.067, -0.038, z + end * 0.022, Color("#62635a"), forward)
	if delivery:
		# A single molded mask contains the van's upright lamps. Reuse
		# the two grille quads and the same lens quads as the hatchback.
		# Keep the lamp carrier charcoal, with a softly worn top edge
		# under the blue paint. Set the original lenses into this band.
		var mask_bottom := Color("#29312d")
		var mask_top := Color("#535b53")
		_tinted_quad([Vector3(-0.687, -0.028, front), Vector3(0.687, -0.028, front),
			Vector3(0.687, 0.134, front), Vector3(-0.687, 0.134, front)],
			PackedColorArray([mask_bottom, mask_bottom, mask_top, mask_top]), Vector3.FORWARD)
		# Tilt the original shallow upper bar into the dark grille rather
		# than floating it as a flat bright stripe across the square cab.
		var upper := Color("#6b756e")
		var lower := Color("#2e3732")
		_tinted_quad([Vector3(-0.365, 0.013, front - 0.003), Vector3(0.365, 0.013, front - 0.003),
			Vector3(0.417, 0.117, front - 0.014), Vector3(-0.417, 0.117, front - 0.014)],
			PackedColorArray([lower, lower, upper, upper]), Vector3.FORWARD)
	elif hatch:
		# Roll the compact's steel header over the narrow dark intake.
		# The darker underside follows the mouth; the shoulder stays
		# body-colored and meets the original lamps without a new seam.
		var nose_top := _paint.lightened(0.08)
		var nose_cut := _paint.lerp(Color("#333932"), 0.73)
		_tinted_quad([Vector3(-0.402, 0.034, front - 0.014), Vector3(0.402, 0.034, front - 0.014),
			Vector3(0.492, 0.105, front), Vector3(-0.492, 0.105, front)],
			PackedColorArray([nose_cut, nose_cut, nose_top, nose_top]), Vector3.FORWARD + Vector3.UP * 0.12)
		_flat_panel(-0.398, 0.398, -0.023, 0.033, front - 0.002, Color("#292e29"), Vector3.FORWARD)
	elif wagon:
		_estate_intake(front)
	else:
		# A period one-piece lamp-and-grille carrier, spanning the main
		# nose above the original bumper. The dark pockets separate the
		# inner and outer modules without mixing in the amber indicators.
		_flat_panel(-0.695, 0.695, -0.011, 0.130, front, Color("#303632"), Vector3.FORWARD)
		# A wider mouth which tucks down toward the bumper, contained inside
		# the painted carrier and clear of the four original lamp modules.
		var z := front - 0.002
		var upper := Color("#6d746d")
		var lower := Color("#222924")
		_tinted_quad([Vector3(-0.191, 0.020, z), Vector3(0.191, 0.020, z),
			Vector3(0.233, 0.095, z), Vector3(-0.233, 0.095, z)],
			PackedColorArray([lower, lower, upper, upper]), Vector3.FORWARD)
	if not hatch and not wagon:
		# A broad stamped surround ties the low sedan lenses and plate
		# together without turning the inset into another lamp.
		# Let the recess darken beneath its upper trim while the lower face
		# catches light. Same panel corners, normals, material and face count.
		var panel_z := rear + 0.001
		var lower := Color("#484e48")
		var tucked := Color("#303733")
		var rim_edge := Color("#797e71")
		var rim_under := Color("#515951")
		_tinted_quad([Vector3(-0.365, -0.026, panel_z), Vector3(0.365, -0.026, panel_z),
			Vector3(0.365, 0.111, panel_z), Vector3(-0.365, 0.111, panel_z)],
			PackedColorArray([lower, lower, tucked, tucked]), Vector3.BACK)
		_tinted_quad([Vector3(-0.365, 0.111, panel_z), Vector3(0.365, 0.111, panel_z),
			Vector3(0.365, 0.133, panel_z), Vector3(-0.365, 0.133, panel_z)],
			PackedColorArray([rim_under, rim_under, rim_edge, rim_edge]), Vector3.BACK)
	if hatch and not delivery:
		# A satin molded liftgate panel bridges the original tail lamps.
		# It stays within the old rear edge and behind the plate and pull.
		var skin := rear + 0.001
		_tinted_quad([Vector3(-0.510, 0.007, skin), Vector3(0.510, 0.007, skin),
			Vector3(0.507, 0.180, skin), Vector3(-0.507, 0.180, skin)],
			PackedColorArray([Color("#343b37"), Color("#343b37"), Color("#555a50"), Color("#555a50")]), Vector3.BACK)
	_flat_panel(-0.144, 0.144, -0.009, 0.072, rear + 0.003, Color("#aba997"), Vector3.BACK)
	_flat_panel(-0.098, 0.098, 0.013, 0.027, rear + 0.005, Color("#535650"), Vector3.BACK)
	if hatch and not delivery:
		# Small molded finger recess above the plate on the compact.
		# Dark underside and a subdued crown, not an extra lens or light.
		_flat_panel(-0.163, 0.163, 0.135, 0.186, rear + 0.005, Color("#41453d"), Vector3.BACK)
		_tinted_quad([Vector3(-0.117, 0.142, rear + 0.007), Vector3(0.117, 0.142, rear + 0.007),
			Vector3(0.143, 0.179, rear + 0.007), Vector3(-0.143, 0.179, rear + 0.007)],
			PackedColorArray([Color("#2a2e29"), Color("#2a2e29"), Color("#686459"), Color("#686459")]), Vector3.BACK)
	if wagon:
		# A small horizontal liftgate release above the number plate.
		_flat_panel(-0.136, 0.136, 0.146, 0.185, rear + 0.004, TRIM, Vector3.BACK)
		_flat_panel(-0.102, 0.102, 0.166, 0.180, rear + 0.006, Color("#999a8a"), Vector3.BACK)
	for side: float in [-1.0, 1.0]:
		var head_in := 0.416 if hatch else 0.366
		var head_out := 0.655 if hatch else 0.676
		var top := 0.106 if hatch else 0.124
		if delivery:
			# The pressed lens has a darker rib below its neutral glass.
			# Keep its four corners and independent amber signal.
			var glass_top := Color("#e4e2d1")
			var rib := Color("#a8aea0")
			var lens_z := front - 0.006
			_tinted_quad([Vector3(side * 0.495, 0.011, lens_z), Vector3(side * 0.647, 0.011, lens_z),
				Vector3(side * 0.647, 0.128, lens_z), Vector3(side * 0.495, 0.128, lens_z)],
				PackedColorArray([rib, rib, glass_top, glass_top]), Vector3.FORWARD)
			_flat_panel(side * 0.506, side * 0.636, 0.082, 0.120, front - 0.008, Color("#efebd7"), Vector3.FORWARD)
			_surface.set_uv2(Vector2(SHELL_TAG.x, side * 0.25))
			_flat_panel(side * 0.495, side * 0.647, -0.027, 0.006, front - 0.009, Color("#be8145"), Vector3.FORWARD)
			_surface.set_uv2(SHELL_TAG)
		elif hatch:
			# Broad low lights and outboard amber corners frame the short hood.
			# Keep the two existing lens faces. The lower optical rib is backed
			# by a darker reflector while the pale upper glass keeps its rim.
			_headlamp_tone(side, Vector2(0.405, 0.644), Vector2(0.027, 0.102),
				front - 0.006, Color("#8f9992"), Color("#e5dbc0"))
			_flat_panel(side * 0.416, side * 0.630, 0.069, 0.094, front - 0.008, Color("#f0e9d8"), Vector3.FORWARD)
			_surface.set_uv2(Vector2(SHELL_TAG.x, side * 0.25))
			_flat_panel(side * 0.644, side * 0.700, 0.017, 0.099, front - 0.009, Color("#b47640"), Vector3.FORWARD)
			_tinted_quad([Vector3(side * 0.700, 0.017, front - 0.009),
				Vector3(side * 0.815, 0.025, front + 0.153),
				Vector3(side * 0.815, 0.096, front + 0.153),
				Vector3(side * 0.700, 0.099, front - 0.009)],
				PackedColorArray([Color("#b47640"), Color("#8b552c"),
					Color("#a36d37"), Color("#b47640")]), Vector3(side, 0.0, -1.0))
			_surface.set_uv2(SHELL_TAG)
		elif not wagon:
			# Light catches the glass crown; the bottom falls into the
			# original carrier. Preserve the two sealed-beam modules.
			_headlamp_tone(side, Vector2(0.487, 0.666), Vector2(0.014, 0.113),
				front - 0.006, Color("#a5aa99"), Color("#eae4cd"))
			_headlamp_tone(side, Vector2(0.282, 0.414), Vector2(0.026, 0.105),
				front - 0.006, Color("#899386"), Color("#cfccb4"))
			_surface.set_uv2(Vector2(SHELL_TAG.x, side * 0.25))
			_flat_panel(side * 0.557, side * 0.698, -0.030, 0.010, front - 0.009, Color("#b2814e"), Vector3.FORWARD)
			_surface.set_uv2(SHELL_TAG)
		elif engraved_wagon:
			# Keep the original lamp envelope; replace the broad painted
			# highlight strip with glass seated inside a dark rubber lip.
			_flat_panel(side * head_in, side * head_out, -0.007, top, front - 0.006, Color("#3e443c"), Vector3.FORWARD)
			var depth := front - 0.008
			var inner := side * (head_in + 0.013)
			var outer := side * (head_out - 0.012)
			var cool := Color("#dddfcc")
			var ribs := Color("#9fa99d")
			_tinted_quad([Vector3(inner,0.009,depth),Vector3(outer,0.009,depth),
				Vector3(outer,top-0.010,depth),Vector3(inner,top-0.010,depth)],
				PackedColorArray([ribs,ribs,cool,cool]),Vector3.FORWARD)
			_flat_panel(side * (head_out - 0.034), side * (head_out + 0.031), -0.006, 0.035, front - 0.009,
				Color("#b2814e"), Vector3.FORWARD)
		else:
			_flat_panel(side * head_in, side * head_out, -0.007, top, front - 0.006, Color("#ded4aa"), Vector3.FORWARD)
			_flat_panel(side * head_in, side * head_out, 0.064, top - 0.008, front - 0.008, Color("#eee6c6"), Vector3.FORWARD)
			_flat_panel(side * (head_out - 0.034), side * (head_out + 0.031), -0.006, 0.035, front - 0.009,
				Color("#b2814e"), Vector3.FORWARD)
		if wagon:
			_wagon_tail_stack(side, rear, engraved_wagon)
		elif delivery:
			_delivery_tail_stack(side)
		else:
			_tail_cluster(side, rear, hatch)


func _headlamp_tone(side: float, span: Vector2, heights: Vector2, z: float,
		shade: Color, highlight: Color) -> void:
	var inner := side * span.x
	var outer := side * span.y
	_tinted_quad([Vector3(inner, heights.x, z), Vector3(outer, heights.x, z),
		Vector3(outer, heights.y, z), Vector3(inner, heights.y, z)],
		PackedColorArray([shade, shade, highlight, highlight]), Vector3.FORWARD)


func _estate_intake(front: float) -> void:
	# A broad pressed eyebrow over a trapezoidal radiator pocket, in the
	# four triangles of the original grille and contrasting insert.
	var top_left := Vector3(-0.347, 0.119, front - 0.013)
	var top_right := Vector3(0.347, 0.119, front - 0.013)
	var back_left := Vector3(-0.310, 0.076, front - 0.002)
	var back_right := Vector3(0.310, 0.076, front - 0.002)
	var floor_left := Vector3(-0.263, -0.025, front - 0.014)
	var floor_right := Vector3(0.263, -0.025, front - 0.014)
	var metal := _paint.darkened(0.14)
	var seam := Color("#4e5047")
	var radiator_base := Color("#222522")
	var radiator_upper := Color("#33372f")
	_tinted_quad([back_left, back_right, top_right, top_left],
		PackedColorArray([seam, seam, metal, metal]), Vector3.FORWARD)
	_tinted_quad([floor_left, floor_right, back_right, back_left],
		PackedColorArray([radiator_base, radiator_base, radiator_upper, radiator_upper]), Vector3.FORWARD)


func _estate_apron(front: float) -> void:
	# Fold the bright upper molding toward the fenders. Keep its low
	# center, lamp gap, original parked envelope and four triangle budget.
	# The return clears both the wider front closeout and the fender skin.
	var low_left := Vector3(-0.739, -0.157, front - 0.022)
	var low_right := Vector3(0.739, -0.157, front - 0.022)
	var top_left := Vector3(-0.744, -0.040, front - 0.010)
	var top_right := Vector3(0.744, -0.040, front - 0.010)
	var crest := _paint.lerp(Color("#78766b"), 0.55)
	_tinted_quad([low_left, low_right, top_right, top_left],
		PackedColorArray([TRIM, TRIM, crest, crest]), Vector3.FORWARD)
	for side: float in [-1.0, 1.0]:
		var low := low_left if side < 0.0 else low_right
		var high := top_left if side < 0.0 else top_right
		var tip := Vector3(side * 0.812, -0.090, front + 0.131)
		_triangle(low, tip, high, TRIM, Vector3(side, 0.0, -1.0),
			Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV, crest)


func _hatch_rear_apron(rear: float) -> void:
	# Turn the little bumper into the rear quarters using the original
	# four triangles. Lean the upper edge down into the existing
	# bumper so it catches light separately from the liftgate and lamps.
	var low_left := Vector3(-0.606, -0.157, rear + 0.020)
	var low_right := Vector3(0.606, -0.157, rear + 0.020)
	var top_left := Vector3(-0.664, -0.038, rear + 0.005)
	var top_right := Vector3(0.664, -0.038, rear + 0.005)
	var crest := Color("#8f8d81")
	var lower := Color("#2a302c")
	var outer := Color("#3e4039")
	_tinted_quad([low_left, low_right, top_right, top_left],
		PackedColorArray([lower, lower, crest, crest]), Vector3.BACK)
	for side: float in [-1.0, 1.0]:
		var low := low_left if side < 0.0 else low_right
		var high := top_left if side < 0.0 else top_right
		var tip := Vector3(side * 0.756, -0.104, rear - 0.104)
		_triangle(low, tip, high, outer, Vector3(side, 0.0, 1.0),
			Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV, crest)


func _estate_rear_apron(rear: float) -> void:
	# The rear protection wraps into the lower corners as molded plastic.
	# Replace, rather than stack over, the original four fascia triangles.
	var lower_left := Vector3(-0.646, -0.157, rear + 0.020)
	var lower_right := Vector3(0.646, -0.157, rear + 0.020)
	var upper_right := Vector3(0.694, -0.040, rear + 0.022)
	var upper_left := Vector3(-0.694, -0.040, rear + 0.022)
	var crest := Color("#62635a")
	_tinted_quad([lower_left, lower_right, upper_right, upper_left],
		PackedColorArray([TRIM, TRIM, crest, crest]), Vector3.BACK)
	for side: float in [-1.0, 1.0]:
		var lower := lower_left if side < 0.0 else lower_right
		var upper := upper_left if side < 0.0 else upper_right
		var tip := Vector3(0.775 * side, -0.085, rear - 0.128)
		_triangle(lower, tip, upper, TRIM, Vector3(side, 0.0, 1.0),
			Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV, crest)


func _delivery_bumper_front(front: float) -> void:
	# The single molded face replaces the two flat strips. Its corners
	# taper into the fenders without giving the utility nose a lower lip.
	var a := Vector3(-0.696, -0.157, front - 0.022)
	var b := Vector3(0.696, -0.157, front - 0.022)
	var c := Vector3(0.700, -0.038, front - 0.007)
	var d := Vector3(-0.700, -0.038, front - 0.007)
	var upper := Color("#686b61")
	var outer := TRIM
	_tinted_quad([a, b, c, d], PackedColorArray([TRIM, TRIM, upper, upper]), Vector3.FORWARD)
	for side: float in [-1.0, 1.0]:
		var low := a if side < 0.0 else b
		var high := d if side < 0.0 else c
		var tip := Vector3(side * 0.825, -0.080, front + 0.155)
		# Reuse the triangle tint's third corner to carry the face's top
		# tone across the tapered return before the tip meets the fender.
		_triangle(low, tip, high, outer, Vector3(side, 0, -1),
			Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV, upper)


func _delivery_rear_tread(rear: float) -> void:
	# Reuse the bumper's four triangles for the molded face and a wide
	# loading tread. The top turns back to the existing cargo sill.
	var a := Vector3(-0.713, -0.157, rear + 0.016)
	var b := Vector3(0.713, -0.157, rear + 0.016)
	var c := Vector3(0.549, -0.094, rear + 0.022)
	var d := Vector3(-0.549, -0.094, rear + 0.022)
	var sill_left := Vector3(-0.524, -0.038, rear - 0.003)
	var sill_right := Vector3(0.524, -0.038, rear - 0.003)
	# Dark rubber under the cargo sill, with a worn edge where
	# boots reach the outer part of the same stamped loading step.
	var return_paint := Color("#29352f")
	var lip_left := Color("#919586")
	var lip_right := Color("#878d82")
	var deck := Color("#3c433a")
	_tinted_quad([a, b, c, d], PackedColorArray([TRIM, TRIM, return_paint, return_paint]), Vector3.BACK)
	_tinted_quad([d, c, sill_right, sill_left], PackedColorArray([lip_left, lip_right, deck, deck]),
		Vector3.UP + Vector3.BACK * 0.25)


func _hatch_bumper_front(front: float) -> void:
	# The compact has a short rounded plastic lip, not the sedan's broad
	# separate trim band. Keep the nose depth, the air slot and the lamps.
	var widths := PackedFloat32Array([-0.812, -0.718, -0.576, 0.576, 0.718, 0.812])
	var depths := PackedFloat32Array([0.108, -0.014, -0.022, -0.022, -0.014, 0.108])
	for i in widths.size() - 1:
		var a := Vector3(widths[i], 0.0, front + depths[i])
		var b := Vector3(widths[i + 1], 0.0, front + depths[i + 1])
		var facing := Vector3((b.z - a.z) / maxf(b.x - a.x, 0.001), 0.0, -1.0).normalized()
		_quad(a + Vector3(0, -0.075, 0), b + Vector3(0, -0.075, 0),
			b + Vector3(0, -0.044, 0.014), a + Vector3(0, -0.044, 0.014),
			Color("#787269"), facing + Vector3.UP)
		_bumper_return(a, b, Vector2(-0.129, -0.075), Vector2(-0.129, -0.075), Color("#444841"), facing)
		_quad(a + Vector3(0, -0.158, 0.015), b + Vector3(0, -0.158, 0.015),
			b + Vector3(0, -0.129, 0), a + Vector3(0, -0.129, 0),
			TRIM.darkened(0.17), facing + Vector3.DOWN)


func _sedan_bumper_front(front: float) -> void:
	# The narrow ledge turns onto the front fenders instead of ending in a
	# square black bar. It occupies the old front depth and wheel width.
	_flat_panel(-0.61, 0.61, -0.156, -0.056, front - 0.020, TRIM, Vector3.FORWARD)
	_flat_panel(-0.61, 0.61, -0.067, -0.038, front - 0.022, Color("#62635a"), Vector3.FORWARD)
	for side: float in [-1.0, 1.0]:
		var start := Vector3(0.61 * side, 0.0, front - 0.020)
		var corner := Vector3(0.76 * side, 0.0, front + 0.011)
		var return_tip := Vector3(0.833 * side, 0.0, front + 0.105)
		_bumper_return(start, corner, Vector2(-0.156, -0.056), Vector2(-0.149, -0.055),
			TRIM, Vector3(side * 0.20, 0.0, -1.0))
		_bumper_return(corner, return_tip, Vector2(-0.149, -0.055), Vector2(-0.122, -0.061),
			Color("#2c302d"), Vector3(side, 0.0, -0.8))
		var bias := Vector3(0.0, 0.0, -0.002)
		_bumper_return(start + bias, corner + bias, Vector2(-0.067, -0.038), Vector2(-0.066, -0.040),
			Color("#62635a"), Vector3(side * 0.20, 0.0, -1.0))
		_bumper_return(corner + bias, return_tip + bias, Vector2(-0.066, -0.040), Vector2(-0.063, -0.050),
			Color("#4d514a"), Vector3(side, 0.0, -0.8))


func _sedan_bumper_rear(rear: float) -> void:
	# Fold the molded rear face into the lower fenders using the four
	# original fascia triangles. The lenses and plate are separate above.
	# Put the wrap outside the tapered steel quarter all the way to its
	# tip so the two skins cannot trade depth along the visible fold.
	var low_left := Vector3(-0.728, -0.157, rear + 0.022)
	var low_right := Vector3(0.728, -0.157, rear + 0.022)
	var high_right := Vector3(0.744, -0.038, rear + 0.009)
	var high_left := Vector3(-0.744, -0.038, rear + 0.009)
	# Bend the face under a dull, broad upper shoulder. All new points
	# stay between the old lower and upper edges and behind the rear limit.
	var upper_left := low_left.lerp(high_left,0.67) + Vector3.BACK * 0.007
	var upper_right := low_right.lerp(high_right,0.67) + Vector3.BACK * 0.007
	var rubber := Color("#2e3430")
	var ridge := Color("#4e534a")
	var shoulder := Color("#737366")
	_tinted_quad([low_left, low_right, upper_right, upper_left],
		PackedColorArray([rubber,rubber,ridge,ridge]), Vector3.BACK)
	_tinted_quad([upper_left, upper_right, high_right, high_left],
		PackedColorArray([ridge,ridge,shoulder,shoulder]), Vector3.BACK)
	for side: float in [-1.0, 1.0]:
		var low := low_left if side < 0.0 else low_right
		var high := high_left if side < 0.0 else high_right
		var rail := upper_left if side < 0.0 else upper_right
		var tip := Vector3(side * 0.827, -0.081, rear - 0.108)
		var outward := Vector3(side, 0.0, 1.0)
		_triangle(tip,rail,low,ridge,outward,Glass.SOLID_UV,Glass.SOLID_UV,Glass.SOLID_UV,rubber)
		_triangle(tip,rail,high,ridge,outward,Glass.SOLID_UV,Glass.SOLID_UV,Glass.SOLID_UV,shoulder)


func _bumper_return(a: Vector3, b: Vector3, edge_a: Vector2, edge_b: Vector2,
		tint: Color, facing: Vector3) -> void:
	_quad(a + Vector3.UP * edge_a.x, b + Vector3.UP * edge_b.x,
		b + Vector3.UP * edge_b.y, a + Vector3.UP * edge_a.y, tint, facing)


func _wagon_tail_stack(side: float, rear: float, shaded: bool) -> void:
	# Upright framing at the sides of the liftgate distinguishes the wagon
	# from the other cars' lower rear clusters. The lens backs are painted
	# onto the same opaque surface; nothing glows on the parked prop.
	var base := rear + 0.004
	_quad(Vector3(side * 0.521, -0.022, base), Vector3(side * 0.751, -0.022, base),
		Vector3(side * 0.737, 0.207, base), Vector3(side * 0.538, 0.207, base), TRIM, Vector3.BACK)
	var lens_z := rear + 0.006
	if shaded:
		# Tinted glass seats the three original lenses in the opaque
		# housing. Keep the corners and all signals on the same planes.
		_wagon_lens_gradient(side, 0.536, 0.736, 0.536, 0.736, -0.008, 0.030, lens_z, Color("#c7bd9f"))
		_wagon_lens_gradient(side, 0.540, 0.732, 0.540, 0.732, 0.036, 0.084, lens_z, Color("#ce884c"))
		_wagon_lens_gradient(side, 0.543, 0.728, 0.550, 0.724, 0.090, 0.193, lens_z, Color("#ad4238"))
		return
	_flat_panel(side * 0.536, side * 0.736, -0.008, 0.030, lens_z, Color("#c7bd9f"), Vector3.BACK)
	_flat_panel(side * 0.540, side * 0.732, 0.036, 0.084, lens_z, Color("#ce884c"), Vector3.BACK)
	_quad(Vector3(side * 0.543, 0.090, lens_z), Vector3(side * 0.728, 0.090, lens_z),
		Vector3(side * 0.724, 0.193, lens_z), Vector3(side * 0.550, 0.193, lens_z),
		Color("#ad4238"), Vector3.BACK)



func _wagon_lens_gradient(side: float, low_in: float, low_out: float, high_in: float, high_out: float,
		lower: float, upper: float, z: float, tone: Color) -> void:
	# Emit the same corners and order as the flat lenses.
	var a := Vector3(side * low_in, lower, z)
	var b := Vector3(side * low_out, lower, z)
	var c := Vector3(side * high_out, upper, z)
	var d := Vector3(side * high_in, upper, z)
	_tinted_quad([a, b, c, d], PackedColorArray([tone.darkened(0.16), tone.darkened(0.16),
		tone.lightened(0.13), tone.lightened(0.13)]), Vector3.BACK)


func _delivery_rubber_guard(side: float) -> void:
	# A tapered hanging rubber flap behind the rear tire. It shares the
	# sprung shell, sits within tire width, and has no collision or lights.
	var top_inner := Vector3(side * 0.673, -0.138, 1.545)
	var top_outer := Vector3(side * 0.885, -0.138, 1.545)
	var fold_inner := Vector3(side * 0.681, -0.276, 1.547)
	var fold_outer := Vector3(side * 0.891, -0.272, 1.547)
	var low_inner := Vector3(side * 0.687, -0.511, 1.587)
	var low_outer := Vector3(side * 0.879, -0.494, 1.587)
	_quad(top_inner, top_outer, fold_outer, fold_inner, Color("#4c5049"), Vector3.BACK)
	_tinted_quad([fold_inner, fold_outer, low_outer, low_inner],
		PackedColorArray([Color("#363a35"), Color("#3a3f39"), Color("#5a5d53"), Color("#474b43")]),
		Vector3.BACK)
	_quad(top_outer, top_inner, fold_inner, fold_outer, Color("#343734"), Vector3.FORWARD)
	_quad(fold_outer, fold_inner, low_inner, low_outer, Color("#343734"), Vector3.FORWARD)


func _delivery_tail_stack(side: float) -> void:
	# Utility rear lamps frame the two cargo doors instead of borrowing
	# the compact's low tail clusters. Follow the tapered cargo corner.
	var red := Color("#a34636")
	red.a = 0.0
	_delivery_tail_lens(side, 0.306, 0.524, red)
	_surface.set_uv2(Vector2(SHELL_TAG.x, side * 0.25))
	_delivery_tail_lens(side, 0.531, 0.664, Color("#c7834e"))
	_surface.set_uv2(SHELL_TAG)


func _delivery_tail_lens(side: float, lower: float, upper: float, tone: Color) -> void:
	var edge := PackedVector3Array()
	for y: float in [lower, upper]:
		var t := inverse_lerp(0.264, 0.860, y)
		edge.append(Vector3(side * lerpf(0.747, 0.690, t), y, lerpf(1.77, 1.72, t)))
	var bias := Vector3.BACK * 0.005
	var inset := Vector3.LEFT * side * 0.125
	var side_lip := Vector3.RIGHT * side * 0.003
	_quad(edge[0] + inset + bias, edge[0] + bias, edge[1] + bias,
		edge[1] + inset + bias, tone, Vector3.BACK)
	_quad(edge[0] + bias, edge[0] + side_lip + Vector3.FORWARD * 0.096,
		edge[1] + side_lip + Vector3.FORWARD * 0.096, edge[1] + bias, tone, Vector3.RIGHT * side)


func _tail_cluster(side: float, rear: float, hatch: bool) -> void:
	# The taller hatch lamp hugs the corner; the sedan has a wide, low
	# cluster with a smaller return. Both faces are part of the opaque batch.
	var inside := (0.535 if hatch else 0.373) * side
	var corner := (0.738 if hatch else 0.775) * side
	var tip := (0.795 if hatch else 0.809) * side
	var z := rear + 0.004
	var side_z := rear - (0.120 if hatch else 0.063)
	var top := 0.176 if hatch else 0.116
	var split := 0.118 if hatch else 0.071
	var low := 0.025 if hatch else -0.009
	# Vertex alpha tags only the red lenses; the shader remains opaque.
	var red := Color("#a34636")
	red.a = 0.0
	var amber := Color("#c7834e")
	_flat_panel(inside, corner, low, split, z, red, Vector3.BACK)
	_surface.set_uv2(Vector2(SHELL_TAG.x, side * 0.25))
	_flat_panel(inside, corner, split, top, z, amber, Vector3.BACK)
	_surface.set_uv2(SHELL_TAG)
	var outward := Vector3.RIGHT * side
	_quad(Vector3(corner, low, z), Vector3(tip, low + 0.011, side_z),
		Vector3(tip, split, side_z), Vector3(corner, split, z), red, outward)
	_surface.set_uv2(Vector2(SHELL_TAG.x, side * 0.25))
	_quad(Vector3(corner, split, z), Vector3(tip, split, side_z),
		Vector3(tip, top - 0.012, side_z), Vector3(corner, top, z), amber, outward)
	_surface.set_uv2(SHELL_TAG)


func _flat_panel(x0: float, x1: float, y0: float, y1: float, z: float, paint: Color, outward: Vector3) -> void:
	_quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), paint, outward)


func _wheel(side: float, axle: float, hatch: bool, delivery := false, sedan := false, parked_wagon := false) -> void:
	# Painted rings and inset steel hubs instead of an extra mesh per wheel.
	# The rubber stays darker than the alloy/steel so the circle reads at distance.
	var rim := Color("#89918a") if hatch else Color("#b5b7a6")
	var cap := Color.TRANSPARENT
	if hatch and not delivery:
		# Smaller dull aluminum centre against the compact's steel rim;
		# retain the rotating atlas and original tire envelope.
		rim = Color("#626962")
		cap = Color("#a7a89a")
	if sedan:
		# The stock notchback has a pressed steel dish, not a white disc.
		# Leave the stamped atlas, tires and rotating UVs unchanged.
		rim = Color("#7b8278")
		cap = Color("#a8a796")
	elif delivery:
		# The commercial van runs dark steel rims with a small raised-looking center.
		# Keep the same stamped atlas, wheel mesh and angle.
		rim = Color("#606660")
		cap = Color("#b1b3a7")
	elif parked_wagon:
		# An aged painted dish and lighter pressed centre distinguish the
		# civilian estate from the work van without extra hub geometry.
		rim = Color("#727972")
		cap = Color("#c9cbb9")
	var profiles := PackedVector2Array([Vector2(0.743, WHEEL_RADIUS),
		Vector2(0.892, WHEEL_RADIUS), Vector2(0.932, 0.293), Vector2(0.941, 0.174)])
	var colors := PackedColorArray([TIRE, Color("#383b37"), TIRE])
	var outward := Vector3.RIGHT * side
	for i in 10:
		var a := TAU * float(i) / 10.0
		var b := TAU * float(i + 1) / 10.0
		var radial := Vector3(0, -cos((a + b) * 0.5), sin((a + b) * 0.5))
		for row in range(profiles.size() - 1):
			var p := profiles[row]
			var q := profiles[row + 1]
			var normal := radial if row < 2 else outward
			var color := colors[row]
			if delivery and row > 0:
				# Fade from the scuffed outer shoulder into the molded
				# sidewall and dark edge of the pressed steel wheel.
				var inner: Color = DELIVERY_TIRE_SHOULDER[row]
				var outer: Color = DELIVERY_TIRE_SHOULDER[row - 1]
				_tinted_quad([_circle(side, axle, p, a), _circle(side, axle, p, b),
					_circle(side, axle, q, b), _circle(side, axle, q, a)],
					PackedColorArray([outer, outer, inner, inner]), normal)
			else:
				_quad(_circle(side, axle, p, a), _circle(side, axle, p, b), _circle(side, axle, q, b),
					_circle(side, axle, q, a), color, normal)
		var center := Vector3(side * 0.949, HUB_Y, axle)
		_triangle(_circle(side, axle, profiles[-1], a), _circle(side, axle, profiles[-1], b), center,
			rim, outward, _rim_uv(a), _rim_uv(b), Glass.RIM_ORIGIN, cap)
	var inner := _circle(side, axle, profiles[0], 0.0)
	for i in range(1, 9):
		_triangle(inner, _circle(side, axle, profiles[0], TAU * i / 10.0),
			_circle(side, axle, profiles[0], TAU * (i + 1) / 10.0), TIRE, -outward)


func _rim_uv(angle: float) -> Vector2:
	return Glass.RIM_ORIGIN + Vector2(sin(angle), cos(angle)) * Glass.RIM_UV_RADIUS


func _circle(side: float, z: float, profile: Vector2, angle: float) -> Vector3:
	return Vector3(side * profile.x, HUB_Y - cos(angle) * profile.y, z + sin(angle) * profile.y)


func _paint_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, outward: Vector3) -> void:
	_surface.set_uv2(PAINT_TAG)
	_quad(a, b, c, d, color, outward)
	_surface.set_uv2(SHELL_TAG)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, paint: Color, outward: Vector3) -> void:
	_triangle(a, b, c, paint, outward)
	_triangle(a, c, d, paint, outward)


func _triangle(a: Vector3, b: Vector3, c: Vector3, paint: Color, outward: Vector3,
		ta := Glass.SOLID_UV, tb := Glass.SOLID_UV, tc := Glass.SOLID_UV, third_tint := Color.TRANSPARENT) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 0.0000000001:
		return
	var facing := normal.dot(outward) >= 0.0
	normal = normal.normalized() * (1.0 if facing else -1.0)
	var vertices := [a, b, c]
	var coords := [ta, tb, tc]
	for point in ([0, 1, 2] if facing else [0, 2, 1]):
		_surface.set_color(third_tint if point == 2 and third_tint.a > 0.0 else paint)
		_surface.set_normal(normal)
		_surface.set_uv(coords[point])
		_surface.add_vertex(vertices[point])
