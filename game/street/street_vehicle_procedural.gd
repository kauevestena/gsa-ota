extends "res://street/street_vehicle_art.gd"
## Cold-path geometry shared by fleet and standalone vehicle authors.

var _surface := SurfaceTool.new()
var _paint: Color
var _taxi_mark_panels: Array[Array] = []
var sedan_rocker_press := true
var sedan_deck_press := true
var sedan_rub_profile := true
var compact_rub_profile := true
var parked_wagon_rub_profile := true
var parked_wagon_grip_profile := true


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
			if compact_sill and zb <= -0.879:
				_compact_bonnet(shoulder_a, shoulder_b, center_a, center_b, nose)
			elif sedan_hood and zb <= -0.879:
				_sedan_hood_quad(shoulder_a, shoulder_b, center_a, center_b, nose)
			elif sedan_hood and sedan_deck_press and za >= 1.3399:
				_sedan_deck_quad(shoulder_a, shoulder_b, center_a, center_b, tail)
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
				if compact_sill and side < 0.0 and is_equal_approx(za, AXLES[1] + ARCH_RADIUS * 0.46) \
						and is_equal_approx(zb, AXLES[1] + ARCH_RADIUS * 0.83):
					_compact_filler_seam([belt_a, belt_b, shoulder_b, shoulder_a])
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
			if sedan_hood and sedan_rocker_press:
				# Press the original straight threshold lower and inward between
				# the wheel openings, without adding triangles or widening the car.
				low_a = _sedan_rocker_edge(low_a, side)
				low_b = _sedan_rocker_edge(low_b, side)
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
					if sedan_rocker_press and _sedan_rocker_station(lower[i]):
						var ink := tones[i].darkened(0.025)
						ink.a = tones[i].a
						tones[i] = ink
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
			if compact_rub_profile:
				# A raised graphite moulding with a rounded-looking satin shoulder.
				# Keep the compact's original taper and door span.
				var heights := [Vector2(.065,.091),Vector2(.078,.101),Vector2(.127,.126),Vector2(.142,.135)]
				var folds := [0.0,.008,.008,0.0]
				var tones := [Color("#303630"),Color("#444b41"),Color("#72796a"),leading_edge]
				for row in 3:
					var lo:Vector2=heights[row]
					var hi:Vector2=heights[row+1]
					var a0:=x0+side*float(folds[row])
					var b0:=x1+side*float(folds[row])
					var a1:=x0+side*float(folds[row+1])
					var b1:=x1+side*float(folds[row+1])
					_tinted_quad([Vector3(a0,lo.x,front),Vector3(b0,lo.y,back),
						Vector3(b1,hi.y,back),Vector3(a1,hi.x,front)],
						PackedColorArray([tones[row],tones[row],tones[row+1],tones[row+1]]),Vector3.RIGHT*side)
			else:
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
			if sedan_rub_profile:
				# Raised, beveled side moulding on the sedan/taxi. The
				# same outer door span; only the strip's crown is raised.
				var heights := [Vector2(.081,.091),Vector2(.092,.102),Vector2(.136,.129),Vector2(.150,.142)]
				var folds := [0.0,.009,.009,0.0]
				var tones := [Color("#353a34"),Color("#4b5147"),Color("#777e6b"),cap]
				for row in 3:
					var lo:Vector2=heights[row]
					var hi:Vector2=heights[row+1]
					var a0:=outer_a+side*float(folds[row])
					var b0:=outer_b+side*float(folds[row])
					var a1:=outer_a+side*float(folds[row+1])
					var b1:=outer_b+side*float(folds[row+1])
					_tinted_quad([Vector3(a0,lo.x,nose_z),Vector3(b0,lo.y,tail_z),
						Vector3(b1,hi.y,tail_z),Vector3(a1,hi.x,nose_z)],
						PackedColorArray([tones[row],tones[row],tones[row+1],tones[row+1]]),Vector3.RIGHT*side)
			else:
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
			if parked_wagon_rub_profile:
				# Recessed underside, satin shoulder and rolled crown. Keep the
				# former door span and panel margins, no collider change.
				var heights := [Vector2(.071,.073),Vector2(.090,.091),Vector2(.139,.138),Vector2(.160,.158)]
				var folds := [0.0,.006,.006,0.0]
				var tones := [Color("#383b34"),Color("#53574d"),Color("#777a61"),satin]
				for row in 3:
					var lo:Vector2=heights[row]
					var hi:Vector2=heights[row+1]
					var a0:=xa+side*float(folds[row])
					var b0:=xb+side*float(folds[row])
					var a1:=xa+side*float(folds[row+1])
					var b1:=xb+side*float(folds[row+1])
					_tinted_quad([Vector3(a0,lo.x,front),Vector3(b0,lo.y,rear),
						Vector3(b1,hi.y,rear),Vector3(a1,hi.x,front)],
						PackedColorArray([tones[row],tones[row],tones[row+1],tones[row+1]]),Vector3.RIGHT*side)
			else:
				_tinted_quad([Vector3(xa, 0.071, front), Vector3(xb, 0.073, rear),
					Vector3(xb, 0.158, rear), Vector3(xa, 0.16, front)],
					PackedColorArray([rubber, rubber, satin, satin]), Vector3.RIGHT * side)
			if parked_wagon_grip_profile:
				# Center the raised pulls over the existing two inset door
				# pockets, preserving the engraved paint and panel seams.
				for grip_z: float in [-.0983,.8443]:
					_wagon_grip(sections, side, grip_z)
			continue
		# Keep the narrow original strip on the other bodies.
		var x := side * (0.859 if hatch else 0.881)
		_quad(Vector3(x, 0.100, -0.81), Vector3(x, 0.100, 0.83),
			Vector3(x, 0.134, 0.83), Vector3(x, 0.134, -0.81), TRIM, Vector3.RIGHT * side)


func _wagon_grip(sections: PackedVector3Array, side: float, z: float) -> void:
	# A shallow, tapered opaque pull on the existing door plane. The
	# two low triangular ends keep its visual shape inside mirror span.
	var front := z-.086
	var rear := z+.086
	var xf := side*(_profile(sections, front).x+.001)
	var xr := side*(_profile(sections, rear).x+.001)
	var xo_f := side*(_profile(sections, front+.018).x+.015)
	var xo_r := side*(_profile(sections, rear-.018).x+.015)
	var bf := Vector3(xf,.171,front)
	var tf := Vector3(xf,.197,front)
	var br := Vector3(xr,.171,rear)
	var tr := Vector3(xr,.197,rear)
	var of := Vector3(xo_f,.184,front+.018)
	var orear := Vector3(xo_r,.184,rear-.018)
	# Two planar bevels meet at a raised continuous ridge. The back
	# is concealed inside the existing door skin.
	_tinted_quad([tf,tr,orear,of],
		PackedColorArray([Color("#77796a"),Color("#77796a"),Color("#989985"),Color("#989985")]),Vector3.UP)
	_tinted_quad([bf,br,orear,of],
		PackedColorArray([Color("#333731"),Color("#333731"),Color("#55584f"),Color("#55584f")]),Vector3.DOWN)
	_triangle(tf,bf,of,Color("#4b4d43"),Vector3.FORWARD)
	_triangle(br,tr,orear,Color("#4b4d43"),Vector3.BACK)


func _sedan_rocker_station(edge: Vector3) -> bool:
	return absf(edge.z) <= 0.835 and edge.y <= -0.274


func _sedan_rocker_edge(edge: Vector3, side: float) -> Vector3:
	if not _sedan_rocker_station(edge):
		return edge
	return edge - Vector3.RIGHT * side * 0.031 - Vector3.UP * 0.068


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
			# Keep the same fold geometry. Both triangles inherit the
			# neighboring paint station. Shade the tucked edge more clearly
			# than the outer skin, without drawing a line across the diagonal.
			_triangle(upper[i], upper[i + 1], lower[i + 1], top_a, outward,
				Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV, top_b.darkened(0.45), top_b)
			_triangle(lower[i + 1], lower[i], upper[i], top_b.darkened(0.45), outward,
				Glass.SOLID_UV, Glass.SOLID_UV, Glass.SOLID_UV, top_a, top_a.darkened(0.45))
		floor_edges.append(lower)
	for i in range(stations.size() - 1):
		_quad(floor_edges[0][i], floor_edges[1][i], floor_edges[1][i + 1], floor_edges[0][i + 1],
			TRIM, Vector3.DOWN)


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

# A gently crowned stamped trunk lid instead of the flat rear deck.
# The ends meet the stock rear glass and tail, the shoulders are unchanged,
# and the original panel triangles remain the entire surface.
func _sedan_deck_quad(a: Vector3, b: Vector3, ca: Vector3, cb: Vector3, tail: float) -> void:
	var fa := smoothstep(1.34, 1.53, a.z) * (1.0 - smoothstep(1.77, tail, a.z))
	var fb := smoothstep(1.34, 1.53, b.z) * (1.0 - smoothstep(1.77, tail, b.z))
	ca.y += 0.036 * fa
	cb.y += 0.036 * fb
	var stock := _paint.lightened(0.062)
	var side := signf(a.x)
	var na := Vector3(side * 0.18 * fa, 1.0, 0.0).normalized()
	var nb := Vector3(side * 0.18 * fb, 1.0, 0.0).normalized()
	_surface.set_uv2(PAINT_TAG)
	_tinted_quad([a,b,cb,ca], PackedColorArray([
		stock.darkened(0.09 * fa), stock.darkened(0.09 * fb),
		stock.lightened(0.06 * fb), stock.lightened(0.06 * fa)]),
		Vector3.UP, PackedVector2Array(), PackedVector3Array([na,nb,Vector3.UP,Vector3.UP]))
	_surface.set_uv2(SHELL_TAG)


# Compact hood: a softer stretched panel, not the sedan's stamped V.
# The outer shoulder and the nose and glass joins stay at stock height.
func _compact_bonnet(a: Vector3, b: Vector3, ca: Vector3, cb: Vector3, nose: float) -> void:
	var fa := _hood_crown(a.z, nose)
	var fb := _hood_crown(b.z, nose)
	ca.y += 0.028 * fa
	cb.y += 0.028 * fb
	var stock := _paint.lightened(0.062)
	var side := signf(a.x)
	var na := Vector3(side * 0.19 * fa, 1.0, 0.0).normalized()
	var nb := Vector3(side * 0.19 * fb, 1.0, 0.0).normalized()
	_surface.set_uv2(PAINT_TAG)
	_tinted_quad([a, b, cb, ca], PackedColorArray([
		stock.darkened(0.13 * fa), stock.darkened(0.13 * fb),
		stock.lightened(0.09 * fb), stock.lightened(0.09 * fa)]),
		Vector3.UP, PackedVector2Array(), PackedVector3Array([na, nb, Vector3.UP, Vector3.UP]))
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


func _compact_filler_seam(panel: Array[Vector3]) -> void:
	# The left-rear flap is pressed into the compact's existing rear
	# quarter. Follow its two triangles, not the wheel cutout below them.
	const HALF_EDGE := Vector2(0.43, 0.39)
	const CENTER := Vector2(0.50, 0.52)
	_surface.set_uv2(PAINT_TAG)
	for i in 8:
		var t := (float(i) + 0.5) * TAU / 8.0
		var next := t + TAU / 8.0
		var a := Vector2(cos(t), sin(t)) * HALF_EDGE
		var b := Vector2(cos(next), sin(next)) * HALF_EDGE
		var tones := PackedColorArray([_paint.darkened(0.36), _paint.darkened(0.36),
			_paint.darkened(0.23), _paint.darkened(0.23)])
		if sin(t) + sin(next) > 0.6:
			tones[2] = _paint.lightened(0.15)
			tones[3] = _paint.lightened(0.15)
		_tinted_quad([_compact_flap_point(panel, CENTER + a),
			_compact_flap_point(panel, CENTER + b),
			_compact_flap_point(panel, CENTER + b * 0.83),
			_compact_flap_point(panel, CENTER + a * 0.83)], tones, Vector3.LEFT)
	_surface.set_uv2(SHELL_TAG)


func _compact_flap_point(panel: Array[Vector3], uv: Vector2) -> Vector3:
	var point: Vector3
	if uv.x >= uv.y:
		point = panel[0] * (1.0 - uv.x) + panel[1] * (uv.x - uv.y) + panel[2] * uv.y
	else:
		point = panel[0] * (1.0 - uv.y) + panel[2] * uv.x + panel[3] * (uv.y - uv.x)
	# A tiny offset avoids z fighting; the shell and physical envelope stay.
	return point + Vector3.LEFT * 0.0015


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
	if compact_post_end == -1:
		a = _compact_post_point(a)
		d = _compact_post_point(d)
		lower_a = _compact_post_point(lower_a)
		upper_a = _compact_post_point(upper_a)
	elif compact_post_end == 1:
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
	elif compact_aft == COMPACT_FRONT_SEAL:
		_compact_front_glass_rim(a, b, c, d, lower_a, lower_b, upper_a, upper_b, outward, rim_paint)
	elif compact_aft == SEDAN_FRONT_SEAL:
		_sedan_front_glass_rim(a, b, c, d, lower_a, lower_b, upper_a, upper_b, outward, rim_paint)
	else:
		_quad(a, b, lower_b, lower_a, TRIM, outward)
		# The shared center pillar is satin black on the compact and sedan.
		# Only the compact also moves its longitudinal registration.
		var post_base := _paint if compact_post_end != 0 else rim_paint
		var post_tone := Color("#414641").lerp(post_base, 0.17)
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


# The sedan retains painted front pillars and the stock glass plane.
# Feather a matte weather seal into the original six surrounding faces.
func _sedan_front_glass_rim(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		lower_a: Vector3, lower_b: Vector3, upper_a: Vector3, upper_b: Vector3,
		outward: Vector3, rim_paint: Color) -> void:
	_quad(a, b, lower_b, lower_a, TRIM, outward)
	var rubber := Color("#343d38").lerp(rim_paint, 0.18)
	var header := rim_paint.lightened(0.047)
	_tinted_quad([a, lower_a, upper_a, d],
		PackedColorArray([rim_paint, rubber, rubber, rim_paint]), outward)
	_tinted_quad([lower_b, b, c, upper_b],
		PackedColorArray([rubber, rim_paint, rim_paint, rubber]), outward)
	_tinted_quad([upper_a, upper_b, c, d],
		PackedColorArray([rubber, rubber, header, header]), outward)


func _compact_front_glass_rim(a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		lower_a: Vector3, lower_b: Vector3, upper_a: Vector3, upper_b: Vector3,
		outward: Vector3, rim_paint: Color) -> void:
	# Split the existing coplanar rim: dry rubber against the glass and
	# unbroken painted steel to the body edge. The sill and glass stay.
	_quad(a, b, lower_b, lower_a, TRIM, outward)
	var sa := lower_a.lerp(a, 0.27)
	var sb := lower_b.lerp(b, 0.27)
	var sd := upper_a.lerp(d, 0.38)
	var sc := upper_b.lerp(c, 0.38)
	var rubber := Color("#333633").lerp(rim_paint, 0.18)
	_quad(a, sa, sd, d, rim_paint, outward)
	_quad(sa, lower_a, upper_a, sd, rubber, outward)
	_quad(sb, b, c, sc, rim_paint, outward)
	_quad(lower_b, sb, sc, upper_b, rubber, outward)
	_quad(upper_a, upper_b, sc, sd, rubber, outward)
	_quad(sd, sc, c, d, rim_paint.lightened(0.047), outward)


func _compact_post_point(point: Vector3) -> Vector3:
	var sill_shift := lerpf(Glass.DOOR_SPAN.x, Glass.DOOR_SPAN.y, 0.89) - lerpf(-1.08, 1.61, 0.52)
	var height := inverse_lerp(0.270, 0.739, point.y)
	return point + Vector3.BACK * lerpf(sill_shift, 0.056, height)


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
	# A twelve-sided stock moving fleet rolling silhouette reads more circular at
	# normal street distance while preserving its authored radial profile.
	var segments := 12 if (sedan and _sedan_round_wheels()) or (delivery and _delivery_round_wheels()) \
		or (parked_wagon and _parked_wagon_round_wheels()) else _wheel_segments(hatch, delivery)
	for i in segments:
		var a := TAU * float(i) / float(segments)
		var b := TAU * float(i + 1) / float(segments)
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
				var points: Array[Vector3] = [_circle(side, axle, p, a), _circle(side, axle, p, b),
					_circle(side, axle, q, b), _circle(side, axle, q, a)]
				if sedan and row > 0:
					_sedan_tire_flank(points, row, color, normal)
				else:
					_quad(points[0], points[1], points[2], points[3], color, normal)
		var center := Vector3(side * 0.949, HUB_Y, axle)
		var hub_normal := outward
		if delivery and _delivery_dished_hubs():
			# The moving work van uses a shallow pressed steel dish rather
			# than a convex flat-shaded hub. Rim and tire profile are fixed.
			center.x = side * 0.926
			hub_normal = (outward - radial * (0.015 / (profiles[-1].y * cos((b - a) * 0.5)))).normalized()
		elif hatch and not delivery and _compact_dished_hubs():
			# A smaller pressed compact hub dish, using its existing rim
			# fan and atlas. Do not touch the rolling tire or inner cap.
			center.x = side * 0.929
			hub_normal = (outward - radial * (0.012 / (profiles[-1].y * cos((b - a) * 0.5)))).normalized()
		elif sedan and _sedan_dished_hubs():
			# The notchback/taxi has a shallower stamped steel dish than
			# the utility wagon. Preserve the stock cap tint and rim.
			center.x = side * 0.930
			hub_normal = (outward - radial * (0.011 / (profiles[-1].y * cos((b - a) * 0.5)))).normalized()
		elif parked_wagon and _parked_wagon_dished_hubs():
			# A shallow pressed estate hub with the same outer bead, tire,
			# UV and cap tint. The dish falls inboard by 14 mm from the rim.
			center.x = side * 0.927
			hub_normal = (outward - radial * (0.014 / (profiles[-1].y * cos((b - a) * 0.5)))).normalized()
		_triangle(_circle(side, axle, profiles[-1], a), _circle(side, axle, profiles[-1], b), center,
			rim, hub_normal, _rim_uv(a), _rim_uv(b), Glass.RIM_ORIGIN, cap)
	var inner := _circle(side, axle, profiles[0], 0.0)
	for i in range(1, segments - 1):
		_triangle(inner, _circle(side, axle, profiles[0], TAU * i / float(segments)),
			_circle(side, axle, profiles[0], TAU * (i + 1) / float(segments)), TIRE, -outward)


func _wheel_segments(_hatch: bool, _delivery: bool) -> int:
	return 10


func _sedan_round_wheels() -> bool:
	return false


func _delivery_round_wheels() -> bool:
	return false


func _delivery_dished_hubs() -> bool:
	return false


func _compact_dished_hubs() -> bool:
	return false


func _sedan_dished_hubs() -> bool:
	return false


func _parked_wagon_dished_hubs() -> bool:
	return false


func _parked_wagon_round_wheels() -> bool:
	return false

# A felt-gray tread edge feathered through sidewall toward the pressed-steel bead.
# Leave the rolling tire envelope, hub, atlas and surface normals alone.
func _sedan_tire_flank(points: Array[Vector3], row: int, _stock: Color, normal: Vector3) -> void:
	var outer := Color("#42463f") if row == 1 else Color("#31352f")
	var inner := Color("#31352f") if row == 1 else Color("#252724")
	_tinted_quad(points, PackedColorArray([outer, outer, inner, inner]), normal)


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
		ta := Glass.SOLID_UV, tb := Glass.SOLID_UV, tc := Glass.SOLID_UV,
		third_tint := Color.TRANSPARENT, second_tint := Color.TRANSPARENT) -> void:
	var normal := (c - a).cross(b - a)
	if normal.length_squared() < 0.0000000001:
		return
	var facing := normal.dot(outward) >= 0.0
	normal = normal.normalized() * (1.0 if facing else -1.0)
	var vertices := [a, b, c]
	var coords := [ta, tb, tc]
	for point in ([0, 1, 2] if facing else [0, 2, 1]):
		var tint := third_tint if point == 2 else (second_tint if point == 1 else Color.TRANSPARENT)
		_surface.set_color(tint if tint.a > 0.0 else paint)
		_surface.set_normal(normal)
		_surface.set_uv(coords[point])
		_surface.add_vertex(vertices[point])
