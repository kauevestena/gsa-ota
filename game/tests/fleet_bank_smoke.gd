extends SceneTree

const Art = preload("res://street/street_vehicle_art.gd")
const MISSING := "res://street/unavailable_fleet_surface_bank.zst"
const CORRUPT := "user://fleet-source-bank-corrupt.zst"


func _initialize() -> void:
	var rows := Art._read_fleet_bank(Art.FLEET_BANK_PATH)
	if rows.size() != 5 or not Art._read_fleet_bank(MISSING).is_empty():
		_fail("Stock fleet inventory or missing-file fallback changed")
		return
	var blob := FileAccess.get_file_as_bytes(Art.FLEET_BANK_PATH)
	blob[0] ^= 1
	var file := FileAccess.open(CORRUPT, FileAccess.WRITE)
	if file == null:
		_fail("Could not write damaged-bank fixture")
		return
	file.store_buffer(blob)
	file.close()
	var rejected := Art._read_fleet_bank(CORRUPT).is_empty()
	DirAccess.remove_absolute(CORRUPT)
	if not rejected:
		_fail("The fleet bank accepted damaged data")
		return

	# Healthy packed fleet entries never need the authored builder.
	for key in rows:
		if not _exact_fresh_car(key, rows[key]):
			_fail("The packed stock fleet changed before procedural fallback")
			return
	if (Art._fallback_builder != null or ResourceLoader.has_cached("res://street/street_vehicle_builder.gd")
			or ResourceLoader.has_cached("res://street/street_vehicle_procedural.gd")):
		_fail("Healthy stock fleet unexpectedly loaded the procedural builder")
		return
	Art._fleet_surfaces.clear()
	Art._fleet_bank.clear()
	Art._fleet_bank_checked = false

	for key in rows:
		var source := Art.new()._surface_arrays(key[0], key[1], key[2])
		if var_to_bytes(source) != var_to_bytes(rows[key]) or not _exact_fresh_car(key, source) or Art._fleet_bank.has(key):
			_fail("Stock bodywork, mesh ownership or one-time consumption changed")
			return
	var hatch_paint := Color("#815c50")
	var hatch := [Art.Style.HATCHBACK, hatch_paint, false]
	if not _compact_center_post(rows[hatch], hatch_paint):
		_fail("The hatch needs dark caps on both center pillars only")
		return
	print("GSA_OTA_COMPACT_CENTER_POST_PASS")
	if not _compact_wheel_arch_returns(rows[hatch]):
		_fail("The compact's wheel returns lost their four inset painted crowns")
		return
	print("GSA_OTA_COMPACT_ARCH_RETURNS_PASS")
	if not _compact_roof_press_paint(rows[hatch], hatch_paint):
		_fail("The compact's two-tone paint must stay on its original roof pressing")
		return
	print("GSA_OTA_COMPACT_ROOF_PRESS_PAINT_PASS 20")
	print("GSA_OTA_COMPACT_ROOF_GUTTERS_PASS 4")

	var van_paint := Color("#8a9986")
	var van := [Art.Style.DELIVERY, van_paint, false]
	if not _delivery_rear_press(rows[van], van_paint):
		_fail("The van's stamped returns must stay on both opaque rear doors")
		return
	print("GSA_OTA_DELIVERY_REAR_PRESS_PASS 24")
	if not _loading_step(rows[van]):
		_fail("The delivery step must retain its lowered lip and shaded return on the original four triangles")
		return
	print("GSA_OTA_DELIVERY_LOADING_STEP_PASS 4")
	if not _cargo_rubber_rail(rows[van]):
		_fail("The two cargo rail faces lost their original slope or satin lip")
		return
	print("GSA_OTA_DELIVERY_CARGO_RAIL_PASS 4")
	if not _delivery_tire_shoulder(rows[van]):
		_fail("The three shoulder tones must stay on the original four tires")
		return
	print("GSA_OTA_DELIVERY_TIRE_SHOULDER_PASS 144")

	var sedan_paint := Color("#667782")
	var sedan := [Art.Style.SEDAN, sedan_paint, false]
	if not _sedan_backlight_seal(rows[sedan], sedan_paint):
		_fail("The sedan needs opaque rubber on the two backlight sides and header only")
		return
	print("GSA_OTA_SEDAN_BACKLIGHT_SEAL_PASS")
	var taxi := [Art.Style.SEDAN, Color("#a58a4d"), true]
	var ordinary := Art.new()._surface_arrays(taxi[0], taxi[1])
	if not _taxi_additions_only(ordinary, rows[taxi]):
		_fail("The taxi must retain the whole sedan mesh, with only its sign and side markings added")
		return
	print("GSA_OTA_DEPOT_PERIOD_TAXI_PASS")
	print("GSA_OTA_DEPOT_TAXI_FLANK_MARKS_PASS")

	var depot := [Art.Style.WAGON, Color("#826f58"), true]
	if not _depot_wagon_rim(rows[depot]):
		_fail("The parked estate needs four inset, painted hub dishes on the existing rim triangles")
		return
	print("GSA_OTA_PARKED_WAGON_DISH_PASS")
	if not _estate_rub_moulding(rows[depot]):
		_fail("The wagon needs its satin cap on the two flank strips only")
		return
	print("GSA_OTA_PARKED_WAGON_SATIN_STRIPS_PASS 4")
	if not _depot_wagon_bonnet(rows[depot], depot[1]):
		_fail("The parked estate needs one smoothly shaded bonnet with its original crown and painted edge")
		return
	print("GSA_OTA_PARKED_WAGON_BONNET_PASS 32 additional faces")
	if not _parked_wagon_lamp_gaskets(rows[depot]):
		_fail("The parked wagon must have a dark lip around both unlit glass lenses")
		return
	print("GSA_OTA_PARKED_WAGON_LAMP_GASKET_PASS")
	print("GSA_OTA_PARKED_WAGON_BONNET_NORMALS_PASS")
	if not _parked_radiator_facets(Art.new()._surface_arrays(depot[0], depot[1], false), 2) or not _parked_radiator_facets(rows[depot], 26):
		_fail("The original unstyled intake must stay at two faces; the parked grille adds only coplanar ribs")
		return
	print("GSA_OTA_PARKED_WAGON_RADIATOR_FACETS_PASS 2")
	print("GSA_OTA_PARKED_WAGON_RADIATOR_RIBS_PASS 26")
	if not _parked_wagon_rear_wiper(rows[depot], 2) or not _parked_wagon_rear_wiper(
			Art.new()._surface_arrays(depot[0], depot[1], false), 0):
		_fail("The rear wiper must stay in the lower glass of the parked wagon only")
		return
	print("GSA_OTA_PARKED_WAGON_REAR_WIPER_PASS 4")
	if not _parked_wagon_front_wipers(rows[depot], [4,4]) or not _parked_wagon_front_wipers(
			Art.new()._surface_arrays(depot[0], depot[1], false), [0,0]):
		_fail("The paired parked-variant wipers must stay low on the front glass")
		return
	print("GSA_OTA_PARKED_WAGON_FRONT_WIPERS_PASS 8")
	var touring := Art.new()._surface_arrays(depot[0], depot[1], false)
	if not _parked_wagon_front_openings(rows[depot], touring):
		_fail("The parked estate needs its wider front glass on the original thin planes")
		return
	print("GSA_OTA_PARKED_WAGON_SLIM_PILLAR_PASS 3")
	var custom := [Art.Style.WAGON, Color("#7e456c"), false]
	if not _exact_fresh_car(custom, Art.new()._surface_arrays(custom[0], custom[1], custom[2])):
		_fail("A custom finish did not use procedural geometry")
		return
	Art._fleet_surfaces.clear()
	Art._fleet_bank = Art._read_fleet_bank(MISSING)
	Art._fleet_bank_checked = true
	var stock: Array = rows.keys()[0]
	if not _exact_fresh_car(stock, rows[stock]):
		_fail("Unavailable fleet bank changed the stock fallback")
		return
	if Art._fallback_builder == null or not ResourceLoader.has_cached("res://street/street_vehicle_procedural.gd"):
		_fail("Missing and custom fleet entries must still load the procedural builder")
		return
	print("GSA_OTA_FLEET_BUILDER_LAZY_PASS ", rows.size())
	print("GSA_OTA_FLEET_BANK_EXACT_PASS ", rows.size())
	quit()


func _parked_wagon_front_openings(parked: Array, ordinary: Array) -> bool:
	var narrow := _wagon_opening_edges(parked)
	var before := _wagon_opening_edges(ordinary)
	# Each wide point occurs on the same unaltered front and side planes.
	# Positive deltas describe glass gained inside the original silhouette.
	var gain := Vector3(narrow.x - before.x, before.y - narrow.y, before.z - narrow.z)
	print("Parked estate front opening gains (mm): ", gain * 1000.0)
	return gain.x > 0.039 and gain.x < 0.050 \
		and gain.y > 0.032 and gain.y < 0.045 and is_equal_approx(gain.y, gain.z)


func _wagon_opening_edges(arrays: Array) -> Vector3:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var coords: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bounds := Vector3(0.0, INF, INF)
	var front: Array[Vector2] = []
	var sides: Array[Vector2] = []
	for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
		front.append(Art.Glass.texcoord(Art.Glass.Pane.FRONT, corner))
		sides.append(Art.Glass.texcoord(Art.Glass.Pane.SIDE_FRONT, corner))
	for i in vertices.size():
		var at := vertices[i]
		if front.has(coords[i]) and normals[i].z < -0.60:
			if not is_equal_approx(at.z, lerpf(-1.08, -0.58, inverse_lerp(0.274, 0.717, at.y))):
				return Vector3.INF
			bounds.x = maxf(bounds.x, absf(at.x))
		elif sides.has(coords[i]) and absf(normals[i].x) > 0.90:
			if not is_equal_approx(absf(at.x), lerpf(0.764, 0.610, inverse_lerp(0.274, 0.717, at.y))):
				return Vector3.INF
			if at.x < 0.0:
				bounds.y = minf(bounds.y, at.z)
			else:
				bounds.z = minf(bounds.z, at.z)
	return bounds


func _parked_wagon_front_wipers(arrays: Array, expected: Array) -> bool:
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normal: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var halves := [0,0]
	for triangle in range(0,indices.size(),3):
		var matches := 0
		var horizontal := 0.0
		for corner in 3:
			var index := indices[triangle + corner]
			var point := vertices[index]
			if point.y < .29 or point.y > .42 or absf(point.x) > .59 or normal[index].z > -.60:
				continue
			var plane := lerpf(-1.08,-.58,inverse_lerp(.274,.717,point.y))
			var distance := plane - point.z
			if distance < .0065 or distance > .0115:
				continue
			if not colors[index].is_equal_approx(Color("#424740")) and not colors[index].is_equal_approx(Color("#252b26")):
				continue
			matches += 1
			horizontal += point.x
		if matches == 3:
			halves[0 if horizontal < 0.0 else 1] += 1
	return halves == expected


func _compact_roof_press_paint(arrays: Array, body: Color) -> bool:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var count := 0
	var crest := 0
	var gutter_left := 0
	var gutter_right := 0
	var roof := body.lerp(Color("#ad9772"), 0.73)
	for i in vertices.size():
		var at := vertices[i]
		if tags[i] != Art.PAINT_TAG or at.y < 0.7389:
			continue
		if absf(at.x) > 0.6301 or at.z < -0.6601 or at.z > 1.3401 or at.y > 0.8221:
			return false
		var want := roof.lightened(0.043 + 0.072 * (at.y - 0.739) / 0.083)
		# Exactly two side-edge points on each original roof rail have
		# the darker finish; the front/rear headers and crest stay stock.
		if absf(at.x) > 0.6299 and (absf(at.z + 0.26) < 0.0001 or absf(at.z - 0.74) < 0.0001):
			if not is_equal_approx(at.y, 0.739):
				return false
			want = want.lerp(roof.lerp(Color("#49453d"), 0.77), 0.61)
			gutter_left += int(at.x < 0.0)
			gutter_right += int(at.x > 0.0)
		if not colors[i].is_equal_approx(want):
			return false
		count += 1
		crest += int(at.y > 0.82)
	return count == 20 and crest == 1 and gutter_left == 2 and gutter_right == 2


func _cargo_rubber_rail(arrays: Array) -> bool:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tones: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var foot := Color("#353831")
	var lip := Color("#77776a")
	var found := [Vector2i.ZERO, Vector2i.ZERO]
	var ends := [Vector2i.ZERO, Vector2i.ZERO]
	for k in faces:
		var lower := tones[k].is_equal_approx(foot)
		if not lower and not tones[k].is_equal_approx(lip):
			continue
		var v := points[k]
		if absf(v.x) < 0.70 or absf(v.x) > 0.76 or v.z < 0.20 or v.z > 1.77:
			return false
		if absf(v.y - (0.35936 if lower else 0.40108)) > 0.001:
			return false
		var side := int(v.x > 0.0)
		if lower:
			found[side].x += 1
		else:
			found[side].y += 1
		if v.z < 0.30:
			ends[side].x += 1
		elif v.z > 1.70:
			ends[side].y += 1
	return found == [Vector2i(3, 3), Vector2i(3, 3)] and ends == found


func _delivery_rear_press(arrays: Array, body: Color) -> bool:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tones: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var cap := body.lerp(Color("#c9b69a"), 0.78)
	var inner_return := cap.lerp(Color("#596659"), 0.48)
	var panel_low := body.lerp(Color("#bab29c"), 0.69).darkened(0.18)
	var hits := Vector2i.ZERO
	var lowers := Vector2i.ZERO
	for k in faces:
		var is_return := tones[k].is_equal_approx(inner_return)
		var is_lower := tones[k].is_equal_approx(panel_low)
		if not is_return and not is_lower:
			continue
		var at := points[k]
		if absf(at.x) > 0.70 or at.y < 0.40 or at.y > 0.87 or at.z < 1.71 or at.z > 1.76:
			return false
		if uvs[k] != Art.Glass.SOLID_UV:
			return false
		var side := 0 if at.x < 0 else 1
		hits[side] += int(is_return)
		lowers[side] += int(is_lower)
	return hits == Vector2i(9, 9) and lowers == Vector2i(3, 3)


func _estate_rub_moulding(arrays: Array) -> bool:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var roles: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var palette := [Color("#383b34"),Color("#53574d"),Color("#777a61"),Color("#a39b74")]
	var scoped := [Vector3i.ZERO,Vector3i.ZERO]
	var lights := Vector2i.ZERO
	for i in range(0, faces.size(), 3):
		var hits:=0
		var caps:=0
		var side:=-1
		var tones:Array[int]=[]
		for j in 3:
			var k := faces[i+j]
			var tone:=-1
			for index in palette.size():
				if colors[k].is_equal_approx(palette[index]):tone=index;break
			if tone<0:continue
			var at:=vertices[k]
			if absf(at.x)<.875 or absf(at.x)>.894 or absf(at.z)>.831 or at.y<.0709 or at.y>.1601 \
					or uvs[k]!=Art.Glass.SOLID_UV or roles[k]!=Art.SHELL_TAG:return false
			if tone==3 and at.y<.15:return false
			var next_side:=int(at.x>0.0)
			if side>=0 and next_side!=side:return false
			side=next_side
			hits+=1
			caps+=int(tone==3)
			tones.append(tone)
		if hits>0:
			if hits!=3 or tones.max()-tones.min()!=1:return false
			var band:int=tones.min()
			scoped[side][band]+=1
			lights[side]+=caps
	# Original satin-cap witness remains four top-band triangles, with
	# eight additional distinctly scoped underside/shoulder triangles.
	return scoped==[Vector3i(2,2,2),Vector3i(2,2,2)] and lights==Vector2i(3,3)


func _parked_wagon_rear_wiper(arrays: Array, expected: int) -> bool:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tones: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var arm := Color("#4b4a43")
	var blade := Color("#272b28")
	var counts := Vector2i.ZERO
	for i in range(0, faces.size(), 3):
		var hits := Vector2i.ZERO
		for j in 3:
			var k := faces[i + j]
			var point := points[k]
			if absf(point.x) > 0.37 or point.y < 0.31 or point.y > 0.46 \
					or point.z < 1.72 or point.z > 1.85 or uv[k] != Art.Glass.SOLID_UV:
				continue
			hits.x += int(tones[k].is_equal_approx(arm))
			hits.y += int(tones[k].is_equal_approx(blade))
		counts.x += int(hits.x == 3)
		counts.y += int(hits.y == 3)
	return counts == Vector2i(expected, expected)


func _parked_radiator_facets(arrays: Array, expected: int) -> bool:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var matched_faces := 0
	var original_corners := {}
	for t in range(0, indices.size(), 3):
		var hits := 0
		var corners := []
		for offset in 3:
			var k := indices[t + offset]
			var v := positions[k]
			var u := (v.y + .025)/.101
			if u < -0.0001 or u > 1.0001 or absf(absf(v.x)-lerpf(.263,.31,u))>.0001 or absf(v.z-lerpf(-1.950,-1.938,u))>.0001:
				continue
			if normals[k].distance_to(Vector3(0.0,.012,-.101).normalized())>.0001 or arrays[Mesh.ARRAY_TEX_UV2][k]!=Art.SHELL_TAG:
				continue
			hits += 1
			if is_zero_approx(u) or is_equal_approx(u,1.0):
				corners.append(Vector2i(1 if v.x>0.0 else -1, roundi(u)))
		if hits==3:
			matched_faces += 1
			for k: Vector2i in corners:original_corners[k]=true
	return matched_faces==expected and original_corners.size()==4


func _taxi_additions_only(ordinary: Array, taxi: Array) -> bool:
	var coordinates: PackedVector3Array = taxi[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = taxi[Mesh.ARRAY_NORMAL]
	var paint: PackedColorArray = taxi[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = taxi[Mesh.ARRAY_TEX_UV]
	var tags: PackedVector2Array = taxi[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = taxi[Mesh.ARRAY_INDEX]
	var start: int = ordinary[Mesh.ARRAY_INDEX].size()
	if indices.size() != start + (42 + 40) * 3:
		return false
	for attr: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR,
			Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_INDEX]:
		for index in ordinary[attr].size():
			if ordinary[attr][index] != taxi[attr][index]:
				return false
	# The original roof sign remains the first addition, all 42 faces.
	for i in range(start, start + 42 * 3):
		var p := coordinates[indices[i]]
		if absf(p.x) > 0.316 or p.y < 0.683 or p.y > 0.831 or p.z < -0.235 or p.z > -0.037:
			return false
	var sides := Vector2i.ZERO
	for i in range(start + 42 * 3, indices.size(), 3):
		var side := 0 if coordinates[indices[i]].x < 0.0 else 1
		for j in 3:
			var k := indices[i+j]
			var p := coordinates[k]
			# Check the mark's exact position and normal on the newly pressed
			# lower door, not the former approximate x range. The checker
			# must still hug the shell by the original two-millimetre offset.
			var width := lerpf(0.875, 0.878, inverse_lerp(-0.88, 1.34, p.z))
			var expected_x := lerpf(width - 0.080, width, inverse_lerp(-0.343, 0.11, p.y)) + 0.002
			var expected_normal := Vector3(-1.0 if side == 0 else 1.0, -0.080 / 0.453, -0.003 / 2.22).normalized()
			if (0 if p.x < 0.0 else 1) != side or absf(absf(p.x) - expected_x) > 0.00002 \
					or p.y < 0.011 or p.y > 0.099 or p.z < -0.621 or p.z > 0.676 \
					or normals[k].distance_to(expected_normal) > 0.0001 or paint[k].to_html(false) != "564838" \
					or paint[k].a != 1.0 or tags[k] != Vector2.RIGHT or uv[k] != Art.Glass.SOLID_UV:
				return false
		sides[side] += 1
	return sides == Vector2i(20,20)


func _compact_center_post(arrays: Array, paint: Color) -> bool:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var post := Color("#414641").lerp(paint, 0.17)
	var panels := Vector2i.ZERO
	for i in range(0, indices.size(), 3):
		var matched := 0
		var flank := 0
		for j in 3:
			var index := indices[i + j]
			if not colors[index].is_equal_approx(post):
				continue
			var point := positions[index]
			var candidate := 1 if point.x > 0.0 else -1
			if (flank != 0 and flank != candidate) or absf(point.x) < 0.62 or absf(point.x) > 0.74 \
					or point.z < 0.40 or point.z > 0.68 or point.y < 0.267 or point.y > 0.742 \
					or not uv[index].is_equal_approx(Art.Glass.SOLID_UV) or colors[index].a != 1.0:
				return false
			flank = candidate
			matched += 1
		if matched == 3:
			panels[0 if flank < 0 else 1] += 1
		elif matched != 0:
			return false
	return panels == Vector2i(4, 4)


func _compact_wheel_arch_returns(arrays: Array) -> bool:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var tones: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var roles: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var seen := [false, false, false, false]
	for i in points.size():
		var p := points[i]
		if roles[i] != Art.SHELL_TAG or absf(p.y - (Art.HUB_Y + Art.ARCH_RADIUS)) > .00001 \
				or absf(absf(p.z) - Art.AXLES[1]) > .00001:
			continue
		var c := tones[i]
		if absf(p.x) >= .787 and absf(p.x) <= .796 and c.r < .34 and c.g < .30 and c.b < .27:
			seen[(0 if p.z < 0.0 else 2) + (0 if p.x < 0.0 else 1)] = true
	# Count the liftgate, mirrors, outlet, reflector, fuel-door, windshield seal,
	# front wipers, eight intake-rib triangles and 64 additional wheel faces
	# (four wheels, two extra sectors, eight triangles per sector).
	# The four arch crowns are unchanged; eight new side-moulding faces preserve that scope.
	return seen == [true, true, true, true] and faces.size() == (822 + 2 + 16 + 30 + 4 + 16 + 6 + 12 + 8 + 64 + 8) * 3


func _sedan_backlight_seal(arrays: Array, paint: Color) -> bool:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var rubber := Color("#414748").lerp(paint, 0.15)
	var counts := Vector2i.ZERO
	for i in range(0, indices.size(), 3):
		var matched := Vector2i.ZERO
		for j in 3:
			var index := indices[i + j]
			var color := colors[index]
			if color.is_equal_approx(rubber):
				matched.x += 1
			elif color.is_equal_approx(rubber.lightened(0.047)):
				matched.y += 1
			else:
				continue
			var point := positions[index]
			if not uv[index].is_equal_approx(Art.Glass.SOLID_UV) or color.a != 1.0 \
					or point.z < 0.739 or point.z > 1.291 or point.y < 0.273 or point.y > 0.666:
				return false
		if matched == Vector2i(3, 0):
			counts.x += 1
		elif matched == Vector2i(0, 3):
			counts.y += 1
		elif matched != Vector2i.ZERO:
			return false
	return counts == Vector2i(4, 2)


func _depot_wagon_bonnet(arrays: Array, paint: Color) -> bool:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var roles: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var hood := 0
	var raised_middle := false
	var near_front := false
	var by_glass := false
	var shared_normals: Dictionary[Vector3, Vector3] = {}
	var positive_shoulder := false
	var negative_shoulder := false
	for i in range(0, faces.size(), 3):
		var matching := 0
		for j in 3:
			var k := faces[i + j]
			var point := positions[k]
			var color := colors[k]
			if not (color.is_equal_approx(paint.darkened(0.10)) or \
					color.is_equal_approx(paint.lightened(0.034)) or color.is_equal_approx(paint.lightened(0.095))):
				continue
			if roles[k] != Art.PAINT_TAG:
				continue
			if point.z < -1.931 or point.z > -0.879 or point.y < 0.140 or point.y > 0.327 or normals[k].y < 0.85:
				return false
			if shared_normals.has(point) and not normals[k].is_equal_approx(shared_normals[point]):
				return false
			shared_normals[point] = normals[k]
			if absf(point.z + 1.567) < 0.001 and absf(point.x) > 0.55:
				positive_shoulder = positive_shoulder or normals[k].x > 0.14
				negative_shoulder = negative_shoulder or normals[k].x < -0.14
			matching += 1
			if absf(point.x) < 0.001:
				if absf(normals[k].x) > 0.0001:
					return false
				if absf(point.z + 1.567) < 0.001 and point.y > 0.275:
					raised_middle = true
				if absf(point.z + 1.93) < 0.001 and absf(point.y - 0.157) < 0.001:
					near_front = true
				if absf(point.z + 0.88) < 0.001 and absf(point.y - 0.293) < 0.001:
					by_glass = true
		if matching == 3:
			hood += 1
		elif matching != 0:
			return false
	return hood == 64 and raised_middle and near_front and by_glass and faces.size() == (844 + 28 + 4 + 8 + 64 + 4 + 16 + 28 + 24 + 8 + 24) * 3 \
		and positive_shoulder and negative_shoulder


func _parked_wagon_lamp_gaskets(arrays: Array) -> bool:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var roles: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var counts := [Vector3i.ZERO, Vector3i.ZERO]
	var shallow := [Vector2i.ZERO, Vector2i.ZERO]
	for k in faces:
		var pt := positions[k]
		if absf(pt.x) < 0.36 or absf(pt.x) > 0.68 or pt.y < -0.008 or pt.y > 0.125:
			continue
		var side := 0 if pt.x < 0.0 else 1
		if absf(pt.z + 1.942) < 0.0005 and colors[k].is_equal_approx(Color("#3e443c")):
			if roles[k] != Art.SHELL_TAG:
				return false
			counts[side].x += 1
		elif absf(pt.z + 1.944) < 0.0005:
			if absf(pt.x) < 0.378 or absf(pt.x) > 0.665 or roles[k] != Art.SHELL_TAG:
				return false
			if colors[k].is_equal_approx(Color("#dddfcc")):
				counts[side].y += 1
			elif colors[k].is_equal_approx(Color("#9fa99d")):
				counts[side].z += 1
			elif colors[k].is_equal_approx(Color("#dddfcc").lerp(Color("#adbab0"), 0.58)):
				shallow[side].x += 1
			elif colors[k].is_equal_approx(Color("#9fa99d").lerp(Color("#78887b"), 0.58)):
				shallow[side].y += 1
			else:
				return false
	return counts == [Vector3i(6,12,12),Vector3i(6,12,12)] and shallow == [Vector2i(12,12),Vector2i(12,12)]


func _depot_wagon_rim(arrays: Array) -> bool:
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var roles: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var count := 0
	for i in range(0, faces.size(), 3):
		var matched := 0
		var centres := 0
		for j in 3:
			var k := faces[i + j]
			var ink := colors[k].to_html(false)
			if ink not in ["727972", "c9cbb9"]:
				continue
			var position := positions[k]
			var center := uv[k].is_equal_approx(Art.Glass.RIM_ORIGIN)
			if roles[k].x != 0.0 or not is_equal_approx(absf(position.x), 0.927 if center else 0.941):
				return false
			if center:
				if ink != "c9cbb9" or not is_equal_approx(position.y, Art.HUB_Y):
					return false
				centres += 1
			elif ink != "727972" or not is_equal_approx(uv[k].distance_to(Art.Glass.RIM_ORIGIN), Art.Glass.RIM_UV_RADIUS):
				return false
			matched += 1
		if matched != 0:
			if matched != 3 or centres != 1:
				return false
			count += 1
	return count == 48


func _exact_fresh_car(key: Array, expected: Array) -> bool:
	var reference := ArrayMesh.new()
	reference.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, expected)
	var a := Art.make_fleet_car(key[0], key[1], key[2])
	var b := Art.make_fleet_car(key[0], key[1], key[2])
	var ok := a.mesh != b.mesh and a.material_override == b.material_override \
		and a.mesh.get_surface_count() == 1 and b.mesh.get_surface_count() == 1 \
		and a.mesh.surface_get_arrays(0) == reference.surface_get_arrays(0) \
		and b.mesh.surface_get_arrays(0) == reference.surface_get_arrays(0) \
		and a.mesh.get_aabb() == reference.get_aabb() and b.mesh.get_aabb() == reference.get_aabb()
	a.free()
	b.free()
	return ok


func _fail(message: String) -> void:
	push_error(message)
	quit(1)



func _loading_step(arrays: Array) -> bool:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var outer := Color("#29352f")
	var lip_left := Color("#919586")
	var lip_right := Color("#878d82")
	var deck := Color("#3c433a")
	var triangles := 0
	for start in range(0, indices.size(), 3):
		var is_step := true
		var has_fold := false
		for offset in 3:
			var index := indices[start + offset]
			var p := vertices[index]
			var c := colors[index]
			if absf(p.x) > 0.715 or p.y < -0.158 or p.y > -0.037 or p.z < 1.82 or p.z > 1.85:
				is_step = false
				break
			if c.is_equal_approx(outer) or c.is_equal_approx(lip_left) or c.is_equal_approx(lip_right):
				if absf(p.y + 0.094) > 0.00001 or absf(p.z - 1.848) > 0.00001:
					return false
				has_fold = true
			elif not (c.is_equal_approx(deck) or c.is_equal_approx(Art.TRIM)):
				is_step = false
				break
		if is_step and has_fold:
			triangles += 1
	return triangles == 4


func _delivery_tire_shoulder(data: Array) -> bool:
	var positions := {}
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var bands := {Color("#464941"): {}, Color("#2b302c"): {}, Color("#292b26"): {}}
	for i in vertices.size():
		var paint := colors[i]
		if not bands.has(paint):
			continue
		var vertex := vertices[i]
		var axle_expected: float = {Color("#464941"): 0.892, Color("#2b302c"): 0.932, Color("#292b26"): 0.941}[paint]
		if not is_equal_approx(absf(vertex.x), axle_expected):
			return false
		bands[paint][vertex] = true
		positions[vertex] = true
	return positions.size() == 144 and bands[Color("#464941")].size() == 48 \
		and bands[Color("#2b302c")].size() == 48 and bands[Color("#292b26")].size() == 48
