extends "res://tests/drive_loop_smoke.gd"
## Original street mesh under the production walking camera. The player
## and parked collision remain active; only the initial standing mark is set.

const PanelVan = preload("res://street/street_depot_panelvan.gd")
const Glass = preload("res://street/street_traffic_glass.gd")
var _capture := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _stock := "--baseline" in OS.get_cmdline_user_args()
var _lane_gap := INF
var _lane_samples := 0


func _run() -> void:
	await _street()
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var van: StaticBody3D = current_scene.get_node_or_null("DepotPanelVan")
	if not _stock and not _verify_van(van):
		return
	if not _stock and not _verify_rebuilt_body(van):
		return
	walker.global_position = Vector3(21.0, 0.93, -8.4)
	await _ticks(38)
	var camera := root.get_camera_3d()
	var van_pixel := camera.unproject_position(PanelVan.CURB_MARK + Vector3.UP * 0.35)
	print("Depot panel van camera: %s center %s." % [camera.global_transform, van_pixel])
	if not _capture.is_empty():
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.is_empty() or image.save_png(_capture.path_join("depot-panel-van.png")) != OK:
			_fail("Could not capture the original van at the ordinary street viewpoint")
			return
	if _stock:
		quit()
		return
	walker.global_position = Vector3(15.08, 0.93, -8.25)
	await _ticks(8)
	var initial := walker.position
	_key(KEY_W, true)
	await _ticks(96)
	_key(KEY_W, false)
	var advance := initial.z - walker.position.z
	if advance < 6.0 or absf(walker.position.x - initial.x) > 0.02 or camera != root.get_camera_3d():
		_fail("The van must not take away the sidewalk")
		return
	walker.global_position = Vector3(15.08, 0.93, PanelVan.CURB_MARK.z)
	await _ticks(8)
	_key(KEY_D, true)
	await _ticks(16)
	_key(KEY_D, false)
	if walker.position.x < 15.25 or walker.position.x > 15.48:
		_fail("The actual walker did not stop at the van flank: %s" % walker.position)
		return
	print("Depot panel van: %.3f m clear sidewalk, stopped at x %.3f." % [advance, walker.position.x])
	if not await _verify_survey_pass():
		return
	print("GSA_OTA_DEPOT_PANELVAN_PASS")
	quit()


func _verify_rebuilt_body(original: StaticBody3D) -> bool:
	var rebuilt := PanelVan.new().make_van()
	var original_mesh := original.get_node("PanelVanBody") as MeshInstance3D
	var rebuilt_mesh := rebuilt.get_node("PanelVanBody") as MeshInstance3D
	var original_box := original.get_child(1) as CollisionShape3D
	var rebuilt_box := rebuilt.get_child(1) as CollisionShape3D
	var equal: bool = original_mesh.mesh != rebuilt_mesh.mesh \
		and original_mesh.mesh.surface_get_arrays(0) == rebuilt_mesh.mesh.surface_get_arrays(0) \
		and original_mesh.mesh.get_aabb() == rebuilt_mesh.mesh.get_aabb() \
		and original_mesh.material_override != rebuilt_mesh.material_override \
		and original_mesh.material_override.albedo_texture == rebuilt_mesh.material_override.albedo_texture \
		and original_box.transform == rebuilt_box.transform \
		and original_box.shape != rebuilt_box.shape \
		and original_box.shape.size == rebuilt_box.shape.size
	rebuilt.free()
	if not equal:
		_fail("Parked shell rebuild changed geometry, material or collision ownership")
	return equal


func _verify_van(van: StaticBody3D) -> bool:
	if van == null or not van.position.is_equal_approx(PanelVan.CURB_MARK):
		return _reject("Missing original curbside depot van")
	var body := van.get_node_or_null("PanelVanBody") as MeshInstance3D
	if body == null or body.mesh.get_surface_count() != 1:
		return _reject("The van must add only one opaque batch")
	var solid := van.find_children("*", "CollisionShape3D", false, false)
	if solid.size() != 1 or not (solid[0].shape as BoxShape3D).size.is_equal_approx(PanelVan.FOOTPRINT):
		return _reject("The van should use one bounded parking collider")
	var bbox := body.mesh.get_aabb()
	if bbox.position.y < -0.672 or bbox.end.y < 1.06 or bbox.end.y > 1.12 or bbox.size.x > 1.923:
		return _reject("Van silhouette must be taller than the station wagon, on the same street footprint")
	var arrays := body.mesh.surface_get_arrays(0)
	var pts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var cargo_sheet := 0
	var cargo_glass := 0
	for index in pts.size():
		var p := pts[index]
		if p.y > 0.45 and p.z > 0.01:
			cargo_sheet += 1
			cargo_glass += int(uv[index].y < 0.25)
	if cargo_sheet < 20 or cargo_glass != 0:
		return _reject("Panel van must read as a blind-sided cargo box, not another station wagon")
	var triangles := body.mesh.get_faces().size() / 3
	if triangles != 958 or not bbox.is_equal_approx(AABB(Vector3(-0.949, -0.67, -1.953),
			Vector3(1.898, 1.749, 3.906))):
		return _reject("Parked van must keep its envelope and keep the original 802 faces plus eight hinge faces, 64 wheel faces, 52 net roof-press faces and 32 cab pull faces")
	if not _verify_utility_mirrors(arrays):
		return false
	if not _verify_eaves(arrays) or not _verify_wipers(arrays):
		return false
	if not _verify_utility_rims(arrays):
		return false
	if not _verify_front_lens_seats(arrays) or not _verify_upright_lenses(arrays):
		return false
	if not _verify_loading_bumper(arrays):
		return false
	if not _verify_door_number(arrays) or not _verify_side_depot_mark(arrays):
		return false
	if not _verify_cargo_press(body, arrays) or not _verify_slider(arrays):
		return false
	if not _verify_cargo_rear_surround(arrays) or not _verify_rear_door_hinges(arrays):
		return false
	print("Depot panel van: %d triangles, one opaque draw surface; %.3f m highest roof." %
		[triangles, bbox.end.y + van.position.y])
	return true


func _verify_rear_door_hinges(arrays: Array) -> bool:
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	const PALETTE := ["52584e", "555b50", "99a087", "9ea38a"]
	var faces := [0, 0, 0, 0]
	var corners := [0, 0, 0, 0]
	for start in range(0, indices.size(), 3):
		var first := indices[start]
		if colors[first].to_html(false) not in PALETTE:
			continue
		var hinge := int(points[first].x > 0.0) + 2 * int(points[first].y > 0.60)
		var bottom := 0.722 if hinge >= 2 else 0.362
		for i in 3:
			var slot := indices[start + i]
			var point := points[slot]
			var x := absf(point.x)
			var high := is_equal_approx(point.y, bottom + 0.048)
			var far := is_equal_approx(x, 0.633)
			var rake := lerpf(1.88, 1.83, inverse_lerp(0.253, 0.952, point.y)) + 0.004
			var matching := int(point.x > 0.0) + 2 * int(point.y > 0.60) == hinge
			var right_vertex := far if point.x > 0.0 else not far
			var palette_at := int(high) * 2 + int(right_vertex if not high else not right_vertex)
			if not matching or not (far or is_equal_approx(x, 0.535)) \
					or not (high or is_equal_approx(point.y, bottom)) \
					or absf(point.z - rake) > 0.00001 or normals[slot].z < 0.99 \
					or not uv[slot].is_equal_approx(Glass.SOLID_UV) \
					or colors[slot].to_html(false) != PALETTE[palette_at]:
				return _reject("Parked van hinge escaped its two-tone rear-door footprint")
			corners[hinge] |= 1 << (int(high) * 2 + int(far))
		faces[hinge] += 1
	if faces != [2, 2, 2, 2] or corners != [15, 15, 15, 15]:
		return _reject("Both cargo doors need two complete narrow hinge plates")
	print("GSA_OTA_PARKED_VAN_REAR_HINGES_PASS 4")
	return true


func _verify_utility_mirrors(arrays: Array) -> bool:
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var counted := Vector2i.ZERO
	var tall := Vector2.ZERO
	for start in range(0, indices.size(), 3):
		var side := 0
		var top := 0.0
		for offset in 3:
			var point := points[indices[start + offset]]
			var sign_x := int(signf(point.x))
			if absf(point.x) < 0.743 or absf(point.x) > 0.931 or point.y < 0.295 or \
					point.y > 0.508 or point.z < -0.978 or point.z > -0.851 or (side != 0 and sign_x != side):
				side = 0
				break
			side = sign_x
			top = maxf(top, point.y)
		if side != 0:
			var i := 0 if side < 0 else 1
			counted[i] += 1
			tall[i] = maxf(tall[i], top)
	if counted != Vector2i(16, 16) or absf(tall.x - 0.507) > 0.00001 or absf(tall.y - 0.507) > 0.00001:
		return _reject("Both parked van mirrors must be the 16-face tall utility housings inside the wheel envelope")
	print("GSA_OTA_PANELVAN_UTILITY_MIRRORS_PASS 32")
	return true


func _verify_eaves(arrays: Array) -> bool:
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var counts := Vector2i.ZERO
	var corners := 0
	var lip := "99a28b"
	for i in range(0, indices.size(), 3):
		var side := 0
		var dark := 0
		for v in 3:
			var j := indices[i+v]
			if colors[j].is_equal_approx(Color("#555f51")):
				dark += 1
				side = -1 if vertices[j].x < 0.0 else 1
		if dark == 0:
			continue
		corners += dark
		for v in 3:
			var j := indices[i+v]
			var p := vertices[j]
			if p.x * side < 0.58 or p.x * side > 0.741 or p.y < 0.95 or p.y > 1.080 \
					or p.z < -0.731 or p.z > 1.831 or normals[j].x * side <= 0.2 or normals[j].y <= 0.2 \
					or not uv[j].is_equal_approx(Glass.SOLID_UV) \
					or not (colors[j].to_html(false) == lip or colors[j].is_equal_approx(Color("#555f51"))):
				return _reject("Parked van eave paint escaped the original opaque roof bevel")
		counts[0 if side < 0 else 1] += 1
	if counts != Vector2i(6, 6) or corners != 18:
		return _reject("The parked van needs both continuous six-triangle roof gutters")
	print("GSA_OTA_PARKED_VAN_EAVES_PASS")
	return true


func _verify_wipers(arrays: Array) -> bool:
	var pts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var by_pivot := [0, 0]
	for start in range(0, indices.size(), 3):
		var count := 0
		var left := false
		for corner in 3:
			var i := indices[start + corner]
			var tone := colors[i]
			if not (tone.is_equal_approx(Color("#586859")) \
					or tone.is_equal_approx(Color("#60685b")) or tone.is_equal_approx(Color("#4e5d4f"))):
				continue
			var p := pts[i]
			var pane_z := lerpf(-1.12, -0.73, inverse_lerp(0.272, 0.984, p.y))
			if p.y < 0.32 or p.y > 0.46 or absf(p.x) > 0.56 \
					or pane_z - p.z < 0.005 or pane_z - p.z > 0.011:
				return _reject("Parked wiper escaped its windscreen envelope")
			if count == 0:
				left = p.x < 0
			elif left != (p.x < 0):
				return _reject("A parked wiper spans both pivots")
			count += 1
		if count == 3:
			by_pivot[0 if left else 1] += 1
		elif count != 0:
			return _reject("A parked wiper changed an existing van triangle")
	if by_pivot != [6, 6]:
		return _reject("Expected two independent six-triangle parked wipers")
	print("GSA_OTA_PANELVAN_WIPERS_PASS 12")
	return true


func _verify_loading_bumper(arrays: Array) -> bool:
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var old_plane := 0
	var lower := 0
	var upper := 0
	for start in range(0, indices.size(), 3):
		var full := true
		for corner in 3:
			var at := indices[start + corner]
			var p := points[at]
			if absf(p.z - 1.953) > 0.0001 or absf(absf(p.x) - 0.735) > 0.0001:
				full = false
		if not full:
			continue
		old_plane += 1
		for corner in 3:
			var at := indices[start + corner]
			var p := points[at]
			if normals[at].z < 0.999:
				return _reject("Loading bumper changed the original outward plane")
			if absf(p.y + 0.195) < 0.0001 and colors[at].to_html(false) == "272a27":
				lower += 1
			elif absf(p.y + 0.076) < 0.0001 and colors[at].to_html(false) == "656d64":
				upper += 1
			else:
				return _reject("Loading bumper finish must stay on its original rear-facing plane")
	if old_plane != 2 or lower != 3 or upper != 3:
		return _reject("Expected one shaded loading bumper without extra geometry")
	print("GSA_OTA_PARKED_VAN_LOADING_BUMPER_PASS")
	return true


func _verify_utility_rims(arrays: Array) -> bool:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var faces := {}
	for start in range(0, indices.size(), 3):
		var hits := 0
		var centers := 0
		var wheel := Vector2i.ZERO
		for i in 3:
			var index := indices[start + i]
			var tone := colors[index].to_html(false)
			if tone not in ["606660", "b1b3a7"]:
				continue
			var point := vertices[index]
			var side := -1 if point.x < 0.0 else 1
			var axle := -1 if point.z < 0.0 else 1
			var centered := uv[index].is_equal_approx(Glass.RIM_ORIGIN)
			var key := Vector2i(side, axle)
			if (hits != 0 and key != wheel) or absf(point.x) < 0.9409 \
					or absf(point.x) > 0.950 or normals[index].x * side < 0.98:
				return _reject("Wheel finish escaped a steel outer rim")
			if centered:
				if tone != "b1b3a7" or absf(point.y + 0.33) > 0.001 or absf(point.z - 1.2 * axle) > 0.001:
					return _reject("Wheel cap moved away from the original axle")
			elif tone != "606660" or not is_equal_approx(uv[index].distance_to(Glass.RIM_ORIGIN), Glass.RIM_UV_RADIUS):
				return _reject("Rim should retain the stamped wheel texture and dark steel outer dish")
			centers += int(centered)
			hits += 1
			wheel = key
		if hits != 0:
			if hits != 3 or centers != 1:
				return _reject("The pressed wheel should use its original rim triangles")
			faces[wheel] = faces.get(wheel, 0) + 1
	if faces.size() != 4:
		return _reject("All four fixed depot wheels need the utility finish")
	for count: int in faces.values():
		if count != 12:
			return _reject("A steel rim must use its twelve triangles")
	print("GSA_OTA_PARKED_VAN_STEEL_RIMS_PASS")
	return true


func _verify_slider(arrays: Array) -> bool:
	var pts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var counts := Vector3i.ZERO
	for i in range(0, indices.size(), 3):
		var match_count := 0
		for j in 3:
			var k := indices[i + j]
			var c := colors[k].to_html(false)
			var p := pts[k]
			if p.y < 0.35 or p.y > 0.94 or p.z < 0.0 or p.z > 1.28 or \
					not c in ["657268", "84907f", "414e45", "8c9788"]:
				continue
			if p.x < 0.74 or p.x > 0.80 or normals[k].x < 0.99 or not uv[k].is_equal_approx(Glass.SOLID_UV):
				return _reject("The cargo slider must stay on the kerb-side solid panel.")
			match_count += 1
		if match_count == 3:
			var c := colors[indices[i]].to_html(false)
			counts[2 if c == "8c9788" else (1 if c == "414e45" else 0)] += 1
		elif match_count != 0:
			return _reject("The cargo gap must not cross into unrelated faces.")
	if counts != Vector3i(14, 2, 2):
		return _reject("The cargo door needs a folded outline and two separate grip tones.")
	print("GSA_OTA_PARKED_CARGO_SLIDER_PASS")
	return true


func _verify_side_depot_mark(arrays: Array) -> bool:
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var tones := Vector2i.ZERO
	for i in range(0, indices.size(), 3):
		var ink := colors[indices[i]].to_html(false)
		if ink not in ["bec3aa", "aeb9a0"]:
			continue
		for j in 3:
			var k := indices[i + j]
			var p := points[k]
			if colors[k].to_html(false) != ink or normals[k].x > -0.99 or \
					p.x < -0.773 or p.x > -0.752 or p.y < 0.442 or p.y > 0.748 or \
					p.z < 0.388 or p.z > 1.089 or not uv[k].is_equal_approx(Glass.SOLID_UV):
				return _reject("The 07 mark must stay on the solid road-side flank")
		tones[0 if ink == "bec3aa" else 1] += 1
	if tones != Vector2i(14, 4):
		return _reject("Expected a bounded 07 stencil with two aged paint tones")
	print("GSA_OTA_PARKED_DEPOT_SIDE_MARK_PASS")
	return true


func _verify_door_number(arrays: Array) -> bool:
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var faces := 0
	for start in range(0, indices.size(), 3):
		if colors[indices[start]].to_html(false) != "d2cbb3":
			continue
		for corner in 3:
			var at := indices[start + corner]
			var p := points[at]
			var expected_z := lerpf(1.88, 1.83, inverse_lerp(0.253, 0.952, p.y)) + 0.004
			if (colors[at].to_html(false) != "d2cbb3" or normals[at].z < 0.99
					or p.x < -0.5151 or p.x > -0.1819 or p.y < 0.5909 or p.y > 0.7881
					or absf(p.z - expected_z) > 0.0001):
				return _reject("Depot number must stay flush inside the one cargo door")
		faces += 1
	if faces != 12:
		return _reject("Depot number should use only six flat opaque quads")
	return true


func _verify_front_lens_seats(arrays: Array) -> bool:
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var gaskets := Vector2i.ZERO
	var lenses := Vector2i.ZERO
	for i in range(0, indices.size(), 3):
		var first := indices[i]
		var seal := colors[first].is_equal_approx(Color("#353d36"))
		var lens := absf(points[first].z + 1.936) < 0.00001 and absf(points[first].x) >= 0.463
		if not seal and not lens:
			continue
		var side := -1 if points[first].x < 0.0 else 1
		var low := Vector3(0.435, -0.041, -1.934) if seal else Vector3(0.464, -0.011, -1.936)
		var high := Vector2(0.720, 0.137) if seal else Vector2(0.690, 0.105)
		for j in 3:
			var k := indices[i + j]
			var p := points[k]
			var x := p.x * side
			var expected_tint := Color("#353d36") if seal else (
				Color("#a9a89a") if is_equal_approx(p.y, low.y) else Color("#eee5c4"))
			if (not is_equal_approx(x, low.x) and not is_equal_approx(x, high.x)) \
					or (not is_equal_approx(p.y, low.y) and not is_equal_approx(p.y, high.y)) \
					or not is_equal_approx(p.z, low.z) or not normals[k].is_equal_approx(Vector3.FORWARD) \
					or not uv[k].is_equal_approx(Glass.SOLID_UV) or not colors[k].is_equal_approx(expected_tint):
				return _reject("Parked van sealed-beam trim left its original front-light pocket")
		if seal:
			gaskets[0 if side < 0 else 1] += 1
		else:
			lenses[0 if side < 0 else 1] += 1
	if gaskets != Vector2i(2, 2) or lenses != Vector2i(2, 2):
		return _reject("Parked van needs four gasket faces with both original lens quads proud of the rubber")
	print("GSA_OTA_PANELVAN_FRONT_SEATS_PASS 4")
	print("GSA_OTA_PARKED_VAN_LENS_TONE_PASS 4")
	return true


func _verify_upright_lenses(arrays: Array) -> bool:
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var ix := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var lenses := {Vector2i(-1, 0): 0, Vector2i(-1, 1): 0,
		Vector2i(1, 0): 0, Vector2i(1, 1): 0}
	for start in range(0, ix.size(), 3):
		var first := ix[start]
		var paint := colors[first].to_html(false)
		if paint not in ["773c31", "c05c4a", "95663c", "d7aa65"]:
			continue
		var side := -1 if points[first].x < 0.0 else 1
		var amber := int(paint in ["95663c", "d7aa65"])
		var y_limits := Vector2(0.472, 0.523) if amber else Vector2(0.272, 0.465)
		for corner in 3:
			var at := ix[start+corner]
			var g := points[at]
			var expected_z := lerpf(1.88, 1.83, inverse_lerp(0.253, 0.952, g.y)) + 0.004
			var expected_tint := (Color("#95663c") if absf(g.y-y_limits.x)<0.0001 else Color("#d7aa65")) if amber \
				else (Color("#773c31") if absf(g.y-y_limits.x)<0.0001 else Color("#c05c4a"))
			if (not colors[at].is_equal_approx(expected_tint) or signf(g.x) != side
					or minf(absf(absf(g.x)-0.605),absf(absf(g.x)-0.704)) > 0.0001
					or minf(absf(g.y-y_limits.x),absf(g.y-y_limits.y)) > 0.0001
					or absf(g.z-expected_z) > 0.0001 or normals[at].z < 0.99):
				return _reject("Rear lens moved out of the original van shell")
		lenses[Vector2i(side, amber)] += 1
	for count: int in lenses.values():
		if count != 2:
			return _reject("Each rear lens needs only its original two triangles")
	return true


func _verify_cargo_rear_surround(arrays: Array) -> bool:
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var ix := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var faces := 0
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for start in range(0, ix.size(), 3):
		var rear := true
		var left := INF
		var right := -INF
		for j in 3:
			var k := ix[start + j]
			var p := points[k]
			rear = rear and normals[k].z > 0.98 and p.z > 1.82 and p.z < 1.885 and p.y > 0.252 and p.y < 0.953
			left = minf(left, p.x)
			right = maxf(right, p.x)
		if not rear or right - left < 1.35:
			continue
		faces += 1
		for j in 3:
			var pixel := uv[ix[start + j]] * 128.0
			low = low.min(pixel)
			high = high.max(pixel)
	if faces != 2 or low.distance_to(Vector2(73.5, 76.4)) > 0.01 or high.distance_to(Vector2(122.5, 91.0)) > 0.01:
		return _reject("Only the two original solid rear faces should sample the groove below its existing grip.")
	return true


func _verify_cargo_press(body: MeshInstance3D, arrays: Array) -> bool:
	var tile := Rect2i(72, 100, 52, 24)
	var skin := body.material_override as StandardMaterial3D
	if skin == null or skin.next_pass != null or skin.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return _reject("The stamped flank must stay on the one opaque finish")
	var empty := Glass.empty_cabin_atlas().get_image()
	var atlas := skin.albedo_texture.get_image()
	if atlas.get_size() != Vector2i(128, 128) or atlas.get_format() != Image.FORMAT_RGB8 or \
			atlas.get_mipmap_count() != 7 or skin.texture_filter != BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
		return _reject("The parked van must retain its original filtered atlas layout")
	for sample: Vector3i in [Vector3i(99, 105, 204), Vector3i(99, 112, 226),
			Vector3i(99, 116, 238), Vector3i(99, 119, 255)]:
		var tone := atlas.get_pixel(sample.x, sample.y)
		if tone.r8 != sample.z or tone.g8 != sample.z or tone.b8 != sample.z:
			return _reject("The reserved van tile needs the actual steel lip and brighter lower return")
	var original := empty.get_data()
	var stamped := atlas.get_data()
	for level in 8:
		var dim := 128 >> level
		var safe := _cargo_tile_mip(tile, level)
		var offset := empty.get_mipmap_offset(level)
		for y in dim:
			for x in dim:
				if level < 4 and safe.has_point(Vector2i(x, y)):
					continue
				var i := offset + (y * dim + x) * 3
				if original[i] != stamped[i] or original[i+1] != stamped[i+1] or original[i+2] != stamped[i+2]:
					return _reject("Parked cargo paint escaped its reserved texels or mip levels")
	var pts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var faces := Vector2i.ZERO
	for i in range(0, indices.size(), 3):
		var mapped := 0
		var uv_min := Vector2(INF, INF)
		var uv_max := Vector2(-INF, -INF)
		for j in 3:
			var t := uv[indices[i + j]]
			mapped += int(Rect2(tile).has_point(t * 128.0))
			uv_min = uv_min.min(t)
			uv_max = uv_max.max(t)
		if mapped == 3:
			var side := signf(pts[indices[i]].x)
			for j in 3:
				var k := indices[i + j]
				var p := pts[k]
				if signf(p.x) != side or normals[k].x * side < 0.99 or \
						p.z < -0.1201 or p.z > 1.4701 or p.y < 0.2679 or p.y > 1.0251:
					return _reject("Only the broad steel box face may use the cargo press")
			faces[0 if side < 0.0 else 1] += 1
		elif mapped != 0 or not _old_sampling_is_disjoint(tile, uv_min, uv_max):
			return _reject("The cargo press touches an old glass, rim or untextured paint sample")
	if faces != Vector2i(4, 4):
		return _reject("Expected four parked cargo press triangles per side")
	print("Parked cargo press: two steel flanks, separated glass/paint/rim sampling and 65535 extra texture bytes.")
	print("GSA_OTA_PARKED_VAN_CARGO_PRESS_PASS")
	return true


func _cargo_tile_mip(tile: Rect2i, level: int) -> Rect2i:
	var step := float(1 << level)
	var first := Vector2i((Vector2(tile.position) / step).ceil())
	var end := Vector2i((Vector2(tile.end) / step).floor())
	return Rect2i(first, end - first)


func _old_sampling_is_disjoint(tile: Rect2i, uv_min: Vector2, uv_max: Vector2) -> bool:
	# Conservative rectangular hull of all bilinear taps per triangle.
	# Include edges that can repeat. Higher mips are byte-identical.
	for level in 4:
		var dim := 128 >> level
		var lo := Vector2i((uv_min * dim - Vector2.ONE * 0.5).floor())
		var hi := Vector2i((uv_max * dim - Vector2.ONE * 0.5).floor()) + Vector2i.ONE
		var footprint := Rect2i(lo, hi - lo + Vector2i.ONE)
		var safe := _cargo_tile_mip(tile, level)
		for dx: int in [-dim, 0, dim]:
			for dy: int in [-dim, 0, dim]:
				if footprint.intersects(Rect2i(safe.position + Vector2i(dx, dy), safe.size)):
					return false
	return true


func _reject(reason: String) -> bool:
	_fail(reason)
	return false


func _street() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed


func _ticks(frames: int) -> void:
	for frame in frames:
		await physics_frame


func _verify_survey_pass() -> bool:
	await _street()
	var car: SurveyCar = current_scene.get_node("SurveyCar")
	_key(KEY_E, true)
	await _ticks(4)
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, car):
		return _reject("Depot van prevented ordinary survey-car boarding")
	var wheels := car.find_children("*", "CollisionShape3D", false, false)
	if wheels.size() != 1 or not wheels[0].shape is BoxShape3D:
		return _reject("Survey car does not have its expected road collider")
	var sample := _sample_drive.bind(car, wheels[0])
	physics_frame.connect(sample)
	for target: Vector2 in ROUTE.slice(0, 8):
		if not await _drive_toward(car, target):
			physics_frame.disconnect(sample)
			return _reject("Survey car did not reach " + str(target))
	physics_frame.disconnect(sample)
	_key(KEY_W, false)
	_key(KEY_A, false)
	_key(KEY_D, false)
	_key(KEY_SPACE, false)
	print("Panel van lane: %.3f m physical clearance on %d samples, routed %.1f m." %
		[_lane_gap, _lane_samples, _distance_m])
	if _lane_samples < 16 or _lane_gap < 0.42 or _distance_m < 90.0:
		return _reject("The new parking silhouette obstructs the east through lane")
	return true


func _sample_drive(car: SurveyCar, collider: CollisionShape3D) -> void:
	var van_center := PanelVan.CURB_MARK
	if car.global_position.x <= van_center.x:
		return
	var half: Vector3 = (collider.shape as BoxShape3D).size * 0.5
	var box_pose := collider.global_transform
	var extent_x := absf(box_pose.basis.x.x) * half.x + absf(box_pose.basis.z.x) * half.z
	var extent_z := absf(box_pose.basis.x.z) * half.x + absf(box_pose.basis.z.z) * half.z
	if absf(box_pose.origin.z - van_center.z) > PanelVan.FOOTPRINT.z * 0.5 + extent_z:
		return
	_lane_gap = minf(_lane_gap, box_pose.origin.x - van_center.x - PanelVan.FOOTPRINT.x * 0.5 - extent_x)
	_lane_samples += 1
