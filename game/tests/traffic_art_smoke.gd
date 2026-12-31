extends SceneTree
## The production route, lighting, and walking camera from two fixed player
## starting marks. The traffic is not staged or repositioned.

const AmbientCar := preload("res://street/ambient_car.gd")
const WALKER_MARKS := [Vector3(-17.8, 0.90, -1.0), Vector3(17.8, 0.90, 22.0)]
const TRAFFIC_NAMES := ["TrafficWest", "TrafficEast"]
const BODY_NAMES := ["TrafficHatchback", "TrafficSedan"]
# Four extra triangles belong to the hatchback amber returns; separate
# checks pin the sedan roof crown and the original glass joins.
const HATCH_CORNER_TRIANGLES := 4
const HATCH_RELEASE_TRIANGLES := 4
const HATCH_LIFTGATE_TRIANGLES := 2
const HATCH_MIRROR_BEZEL_TRIANGLES := 16
const SEDAN_MIRROR_BEZEL_TRIANGLES := 16 # Twenty inset rear faces replace four flat faces.
const SEDAN_FRONT_WIPER_TRIANGLES := 8
const SEDAN_REAR_PRESS_RETURN_TRIANGLES := 4
const SEDAN_GRILLE_LOUVER_TRIANGLES := 12
# Eight optical strips at two triangles each, verified independently by sedan_glass_fluting_smoke.
const SEDAN_GLASS_FLUTING_TRIANGLES := 16
const SEDAN_TRUNK_RELEASE_TRIANGLES := 4
const SEDAN_FRONT_PLATE_TRIANGLES := 4
const HATCH_EXHAUST_TRIANGLES := 30
const SEDAN_EXHAUST_TRIANGLES := 30
const HATCH_REFLECTOR_TRIANGLES := 4
const HATCH_FUEL_SEAM_TRIANGLES := 16
const HATCH_FRONT_GLASS_SEAL_TRIANGLES := 6 # Twelve rim faces replace six without changing the windshield opening.
const HATCH_FRONT_WIPER_TRIANGLES := 12
const HATCH_INTAKE_RIB_TRIANGLES := 8
const HATCH_WHEEL_SEGMENTS := 12
const SEDAN_WHEEL_SEGMENTS := 12
const STOCK_WHEEL_SEGMENTS := 10
const HATCH_WHEEL_TRIANGLES := 4 * (HATCH_WHEEL_SEGMENTS - STOCK_WHEEL_SEGMENTS) * 8
const SEDAN_WHEEL_TRIANGLES := 4 * (SEDAN_WHEEL_SEGMENTS - STOCK_WHEEL_SEGMENTS) * 8
const SHELL_TRIANGLES := [814 + HATCH_CORNER_TRIANGLES + HATCH_RELEASE_TRIANGLES + HATCH_LIFTGATE_TRIANGLES + HATCH_MIRROR_BEZEL_TRIANGLES + HATCH_EXHAUST_TRIANGLES + HATCH_REFLECTOR_TRIANGLES + HATCH_FUEL_SEAM_TRIANGLES + HATCH_FRONT_GLASS_SEAL_TRIANGLES + HATCH_FRONT_WIPER_TRIANGLES + HATCH_INTAKE_RIB_TRIANGLES + HATCH_WHEEL_TRIANGLES + 8, # Two beveled side mouldings replace four faces with twelve.
	788 + SEDAN_FRONT_WIPER_TRIANGLES + SEDAN_REAR_PRESS_RETURN_TRIANGLES + SEDAN_GRILLE_LOUVER_TRIANGLES + SEDAN_MIRROR_BEZEL_TRIANGLES + SEDAN_EXHAUST_TRIANGLES + SEDAN_WHEEL_TRIANGLES + SEDAN_GLASS_FLUTING_TRIANGLES + SEDAN_TRUNK_RELEASE_TRIANGLES + SEDAN_FRONT_PLATE_TRIANGLES + 8]
const DELIVERY_REAR_GUARD_TRIANGLES := 16
const DELIVERY_DOOR_HINGE_TRIANGLES := 16
const DELIVERY_SLIDE_GUIDE_TRIANGLES := 8
const DELIVERY_PLATE_RECESS_TRIANGLES := 10
const DELIVERY_FRONT_PLATE_TRIANGLES := 4
const DELIVERY_GRILLE_SLAT_TRIANGLES := 6
const DELIVERY_LENS_OPTICS_TRIANGLES := 8
const DELIVERY_UTILITY_MIRROR_TRIANGLES := 16 # Two inset bezels replace the original rear faces.
const CAR_COLLIDER := Vector3(1.73, 1.24, 3.82)
const WALK_FRAMES := 20
const Glass = preload("res://street/street_traffic_glass.gd")
const ServicePickup = preload("res://street/street_service_pickup.gd")
const VehicleArt = preload("res://street/street_vehicle_art.gd")
const ROLL_FRAMES := 25
const RIM_ORIGIN := Vector2(0.25, 0.75)

var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _stock_control := "--baseline" in OS.get_cmdline_user_args()
var _record_roll := "--record-roll" in OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _output.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Traffic art screenshot requires an actual renderer")
		return
	if not _stock_control:
		if not _verify_sky_cue_pane_mask() or not _verify_front_cabin_layers():
			return
		if not _verify_delivery_front_bumper() or not _verify_delivery_short_cab() or \
				not _verify_delivery_roof_shoulder() or not _verify_delivery_bonnet_press():
			return
		if not _verify_compact_mirror_glass() or not _verify_sedan_beam_depth():
			return
		if not _verify_delivery_front_lens_tones() or not _verify_delivery_arch_returns() or not _verify_sedan_arch_tints():
			return
		if not _verify_sedan_door_moulding():
			return
		if not _verify_delivery_utility_tail():
			return
		if not _verify_delivery_windshield_tint() or not _verify_delivery_window_gaskets():
			return
		if not _verify_delivery_vent_window_scope():
			return
		if not _verify_delivery_cargo_panels() or not _verify_delivery_rear_panels() or \
				not _verify_delivery_cargo_latch() or not _verify_delivery_slider_handles() or not _verify_delivery_slide_guide() or not _verify_delivery_front_wipers() \
				or not _verify_delivery_steel_rims() or not _verify_delivery_rubber_guards() \
				or not _verify_delivery_door_hinges():
			return
	for side in 2:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		current_scene.get_node("Center/Content/Street").pressed.emit()
		await scene_changed
		if not _stock_control and side == 0 and not _verify_live_front_cabins():
			return
		var car := current_scene.get_node(TRAFFIC_NAMES[side]) as CharacterBody3D
		if not _stock_control and not _verify_art(car, side):
			return
		var walker := current_scene.get_node("Walker") as CharacterBody3D
		walker.global_position = WALKER_MARKS[side]
		for frame in WALK_FRAMES:
			await physics_frame
		if not _verify_camera_view(car):
			return
		print("Traffic camera %s: (%s) at yaw %.4f" %
			[car.name, car.global_position, car.rotation.y])
		if not _output.is_empty():
			var kind: String = ["hatchback", "sedan"][side]
			await RenderingServer.frame_post_draw
			if not _save_capture("traffic-%s.png" % kind):
				return
			if _record_roll:
				for sample in ROLL_FRAMES:
					if sample > 0:
						await physics_frame
						await RenderingServer.frame_post_draw
					_report_hubs(car, kind, sample)
					if not _save_capture("traffic-%s-roll-%02d.png" % [kind, sample]):
						return
		if not _stock_control and side == 1 and not await _verify_roll(car):
			return
	if not _output.is_empty() and not _stock_control and not await _capture_oncoming_van():
		return
	print("GSA_OTA_TRAFFIC_ART_PASS")
	quit()


func _verify_compact_mirror_glass() -> bool:
	var bank := VehicleArt._read_fleet_bank(VehicleArt.FLEET_BANK_PATH)
	var key := [VehicleArt.Style.HATCHBACK, Color("#815c50"), false]
	if not bank.has(key):
		return _fail("No packed stock hatchback to check")
	var arrays: Array = bank[key]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var bezels := [0, 0]
	var glazing := [0, 0]
	for at in range(0, indices.size(), 3):
		var match_face := true
		var glass := true
		var rim := true
		var side := int(positions[indices[at]].x > 0)
		for corner in 3:
			var index := indices[at + corner]
			var p := positions[index]
			match_face = match_face and (p.x > 0) == bool(side) and absf(p.x) >= 0.80699 \
				and p.y >= 0.29899 and p.y <= 0.40501 and p.z >= -0.877 and p.z <= -0.855
			var plane := lerpf(-0.856, -0.872, inverse_lerp(0.807, 0.950, absf(p.x)))
			glass = glass and absf(plane - p.z - 0.003) < 0.00002 \
				and (colors[index].is_equal_approx(Color("#556663")) or colors[index].is_equal_approx(Color("#a6b0a2")))
			rim = rim and colors[index].is_equal_approx(Color("#363d38"))
		if match_face and glass:
			glazing[side] += 1
		elif match_face and rim:
			bezels[side] += 1
	if glazing != [2, 2] or bezels != [8, 8]:
		return _fail("Both compact mirrors need recessed glass and a continuous opaque bezel")
	print("GSA_OTA_HATCH_MIRROR_GLASS_PASS 2")
	return true


func _capture_oncoming_van() -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	var van := current_scene.get_node_or_null("TrafficDockVan") as CharacterBody3D
	if van == null:
		return _fail("The live delivery van is missing")
	walker.global_position = WALKER_MARKS[1]
	var camera := root.get_camera_3d()
	var draw := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = false
	for tick in range(1800):
		await physics_frame
		var center := van.global_position + Vector3.UP * 0.20
		var depth := -(camera.global_transform.affine_inverse() * center).z
		if depth < 8.0 or depth > 12.0:
			continue
		var facing := (-van.global_basis.z).dot(center.direction_to(camera.global_position))
		var screen := camera.unproject_position(center)
		if facing < 0.78 or not root.get_visible_rect().grow(-150.0).has_point(screen):
			continue
		if absf(screen.x - camera.unproject_position(walker.global_position).x) < 85.0:
			continue
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, center)
		ray.exclude = [van.get_rid()]
		if not van.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		RenderingServer.render_loop_enabled = draw
		if not _verify_camera_view(van):
			return false
		await RenderingServer.frame_post_draw
		if not _save_capture("traffic-delivery-front.png"):
			return false
		print("Delivery van approaching: %.2f m, facing %.3f, normal walker camera." % [depth, facing])
		print("GSA_OTA_LIVE_DELIVERY_FASCIA_PASS")
		return true
	RenderingServer.render_loop_enabled = draw
	return _fail("The ordinary east lane did not yield a readable delivery-van front")


func _verify_sedan_beam_depth() -> bool:
	var modules := [
		[Vector2(0.487, 0.666), Vector2(0.014, 0.113), ["a5aa99", "eae4cd"]],
		[Vector2(0.282, 0.414), Vector2(0.026, 0.105), ["899386", "cfccb4"]],
	]
	for trim: bool in [false, true]:
		var body := VehicleArt.make_fleet_car(VehicleArt.Style.SEDAN,
			Color("#a58a4d") if trim else Color("#667782"), trim)
		var data := body.mesh.surface_get_arrays(0)
		body.free()
		var vertices := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
		var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
		var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		var tags := data[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
		var triangles := data[Mesh.ARRAY_INDEX] as PackedInt32Array
		for lamp: Array in modules:
			for side: float in [-1.0, 1.0]:
				var corners := {}
				var faces := 0
				for i in range(0, triangles.size(), 3):
					var points := 0
					var levels := {}
					for k in 3:
						var vertex := triangles[i + k]
						var p := vertices[vertex]
						var x := p.x * side
						if not is_equal_approx(p.z, -1.942):
							continue
						var col := 0 if is_equal_approx(x, lamp[0].x) else (1 if is_equal_approx(x, lamp[0].y) else -1)
						var row := 0 if is_equal_approx(p.y, lamp[1].x) else (1 if is_equal_approx(p.y, lamp[1].y) else -1)
						if col < 0 or row < 0:
							continue
						if colors[vertex].to_html(false) != lamp[2][row] or colors[vertex].a != 1.0 \
								or normals[vertex].z > -0.999 or not uv[vertex].is_equal_approx(Glass.SOLID_UV) \
								or not tags[vertex].is_equal_approx(Vector2.RIGHT):
							return _fail("The sealed beam must retain its opaque atlas, normals and lens tags.")
						corners[Vector2i(col, row)] = true
						levels[row] = true
						points += 1
					if points == 3 and levels.size() == 2:
						faces += 1
				if faces != 2 or corners.size() != 4:
					return _fail("The sedan beam must grade from its original lower edge to crown.")
	print("GSA_OTA_SEDAN_BEAM_DEPTH_PASS")
	return true


func _verify_delivery_front_lens_tones() -> bool:
	var body := VehicleArt.make_fleet_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var data := body.mesh.surface_get_arrays(0)
	var vertices := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var uv2 := data[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var lamps := Vector2i.ZERO
	var carrier := 0
	for i in range(0, indices.size(), 3):
		var dark := 0
		var edges := 0
		var side := 0
		for j in 3:
			var v := indices[i+j]
			var tone := colors[v].to_html(false)
			if tone not in ["a8aea0", "e4e2d1", "29312d", "535b53"]:
				continue
			var p := vertices[v]
			if normals[v].z > -0.999 or not uv[v].is_equal_approx(Glass.SOLID_UV) \
					or not uv2[v].is_equal_approx(Vector2.RIGHT):
				body.free()
				return _fail("Van front carrier paint changed the light or atlas assignment")
			if tone in ["a8aea0", "e4e2d1"]:
				if absf(p.z + 1.872) > 0.0001 or absf(p.x) < 0.494 or absf(p.x) > 0.648 \
						or (tone == "a8aea0" and absf(p.y - 0.011) > 0.0001) \
						or (tone == "e4e2d1" and absf(p.y - 0.128) > 0.0001):
					body.free()
					return _fail("Van lens tones escaped the original glass")
				side = 0 if p.x < 0 else 1
				dark += 1
			else:
				if absf(p.z + 1.866) > 0.0001 or absf(absf(p.x) - 0.687) > 0.0001 \
						or (tone == "29312d" and absf(p.y + 0.028) > 0.0001) \
						or (tone == "535b53" and absf(p.y - 0.134) > 0.0001):
					body.free()
					return _fail("Van carrier tones escaped the original panel")
				edges += 1
		if dark == 3:
			lamps[side] += 1
		if edges == 3:
			carrier += 1
	body.free()
	if lamps != Vector2i(2, 2) or carrier != 2:
		return _fail("Both delivery lamps should sit in the original shaded carrier")
	print("GSA_OTA_DELIVERY_LENS_CARRIER_PASS")
	return true


func _verify_delivery_short_cab() -> bool:
	var body := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var data := body.mesh.surface_get_arrays(0)
	var vertices := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var front := 0
	var cowl := 0
	var gasket_refs := 0
	var frame_faces := 0
	var cowl_band := Color("#8a9986").lerp(Color("#c9b69a"), 0.78)
	var gasket_tone := cowl_band.lerp(Color("#343a34"), 0.67)
	var lip_z := INF
	var eave_z := -INF
	for i in range(0, indices.size(), 3):
		var pane := true
		for j in 3:
			var at := indices[i + j]
			pane = pane and uv[at].x < 0.25 and uv[at].y < 0.25
		var painted := true
		var frame := true
		var inside := 0
		for j in 3:
			var at := indices[i + j]
			var point := vertices[at]
			var sill := is_equal_approx(point.z, -1.305) and is_equal_approx(point.y, 0.250)
			var glass_edge := is_equal_approx(point.z, -1.156775) and is_equal_approx(point.y, 0.39945)
			painted = painted and (sill or glass_edge) and normals[at].z < -0.65
			var crown := is_equal_approx(point.z, -0.700) and is_equal_approx(point.y, 0.860)
			var upper_seal := is_equal_approx(point.z, -0.75445) and is_equal_approx(point.y, 0.8051)
			var stock_frame := (sill or glass_edge or crown or upper_seal) and normals[at].z < -0.65 \
				and uv[at].is_equal_approx(Glass.SOLID_UV)
			frame = frame and stock_frame
			if glass_edge or upper_seal:
				var rgb := Vector3(colors[at].r, colors[at].g, colors[at].b)
				if rgb.distance_to(Vector3(gasket_tone.r, gasket_tone.g, gasket_tone.b)) < 0.009:
					inside += 1
			var expected := cowl_band.darkened(0.09) if sill else gasket_tone
			painted = painted and Vector3(colors[at].r, colors[at].g, colors[at].b).distance_to(
				Vector3(expected.r, expected.g, expected.b)) < 0.009
		if frame:
			frame_faces += 1
			gasket_refs += inside
		if painted:
			cowl += 1
		if pane:
			front += 1
			for j in 3:
				var z := vertices[indices[i + j]].z
				lip_z = minf(lip_z, z)
				eave_z = maxf(eave_z, z)
	if frame_faces != 8 or gasket_refs != 12:
		body.free()
		return _fail("Keep all eight commercial cab frame faces and twelve muted glass-edge corners.")
	if front != 2 or cowl != 2 or not is_equal_approx(lip_z, -1.156775) or not is_equal_approx(eave_z, -0.75445):
		body.free()
		return _fail("The delivery cab needs its two painted cowl triangles and exact windscreen bounds.")
	for side: float in [-1.0, 1.0]:
		for mark: Vector3 in [Vector3(0.74529 * side, 0.264, 0.1797),
				Vector3(0.678 * side, 0.860, 0.376)]:
			if not vertices.has(mark) and not Array(vertices).any(func(p: Vector3) -> bool:
					return p.distance_squared_to(mark) < 0.00000001):
				body.free()
				return _fail("The shorter delivery cab moved the original cargo pillars.")
	var seam := INF
	for x: float in [-0.744, -0.372, 0.0, 0.372, 0.744]:
		var surface := -INF
		for i in range(0, indices.size(), 3):
			var k := indices[i]
			var v0 := vertices[k]
			var v1 := vertices[indices[i + 1]]
			var v2 := vertices[indices[i + 2]]
			if normals[k].y < 0.70 or maxf(v0.y, maxf(v1.y, v2.y)) >= 0.31 or \
					maxf(v0.z, maxf(v1.z, v2.z)) > -1.02:
				continue
			var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(x, 0.32, -1.305),
				Vector3.DOWN, v0, v1, v2)
			if hit != null:
				surface = maxf(surface, (hit as Vector3).y)
		seam = minf(seam, surface - 0.250)
	body.free()
	if seam < 0.002:
		return _fail("The short bonnet left a gap below the forward windscreen.")
	print("Delivery short cab: front glass %.4f to %.5f m; seal overlap %.2f mm." % [lip_z, eave_z, seam * 1000.0])
	print("GSA_OTA_DELIVERY_SHORT_CAB_PASS")
	print("GSA_OTA_DELIVERY_COWL_PASS")
	print("GSA_OTA_DELIVERY_FRONT_GASKET_PASS 8 faces 12 inside corners")
	return true


func _verify_delivery_roof_shoulder() -> bool:
	var paint := Color("#8a9986")
	var lip := paint.lerp(Color("#c9b69a"), 0.78).lightened(0.086)
	var gutter := lip.lerp(Color("#626b5b"), 0.63)
	var body := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, paint)
	var data := body.mesh.surface_get_arrays(0)
	var points := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var norms := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var tags := data[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var facets := 0
	var high_refs := 0
	var gutter_refs := Vector2i.ZERO
	for k in range(0, indices.size(), 3):
		var face := [indices[k], indices[k + 1], indices[k + 2]]
		var a := points[face[0]]
		var b := points[face[1]]
		var c := points[face[2]]
		if not is_equal_approx(minf(a.y, minf(b.y, c.y)), 0.860) or \
				not is_equal_approx(maxf(a.y, maxf(b.y, c.y)), 0.924):
			continue
		if face.any(func(i: int) -> bool: return tags[i] != VehicleArt.SHELL_TAG or uv[i] != Glass.SOLID_UV):
			continue
		var plane := (c - a).cross(b - a).normalized()
		var flank := absf(plane.x) > absf(plane.z)
		facets += 1
		for i: int in face:
			var low_flank := flank and is_equal_approx(points[i].y, 0.860)
			var expected := gutter if low_flank else lip
			if Vector3(colors[i].r, colors[i].g, colors[i].b).distance_to(
					Vector3(expected.r, expected.g, expected.b)) > 0.009 or colors[i].a != 1.0:
				body.free()
				return _fail("Folded eave shade must stay below the ivory lip and off both ends.")
			if low_flank:
				gutter_refs[0 if points[i].x < 0.0 else 1] += 1
			if is_equal_approx(points[i].y, 0.924):
				high_refs += 1
				if norms[i].dot(Vector3.UP) < 0.978 or norms[i].distance_to(plane) < 0.24:
					body.free()
					return _fail("The delivery van needs a softly shaded upper roof shoulder.")
			elif norms[i].distance_to(plane) > 0.00008:
				body.free()
				return _fail("The delivery roof changed the original lower eave normal.")
	body.free()
	if facets != 8 or high_refs != 12:
		return _fail("Keep the original eight roof-shoulder triangles and both eave levels.")
	if gutter_refs != Vector2i(3, 3):
		return _fail("Expected a folded lower eave on each side of the cargo roof.")
	print("GSA_OTA_DELIVERY_FOLDED_EAVES_PASS")
	return true


func _verify_delivery_bonnet_press() -> bool:
	var body := VehicleArt.make_fleet_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var data := body.mesh.surface_get_arrays(0)
	body.free()
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var pigments: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var tags: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
	var anchors := PackedFloat32Array([-1.86, -1.68, -0.88])
	for index in anchors.size():
		var center_y := -INF
		var edge_y := -INF
		var center_tone := -1.0
		var edge_tone := 2.0
		for i in points.size():
			var q := points[i]
			if tags[i] != VehicleArt.PAINT_TAG or absf(q.z - anchors[index]) > 0.0001 or q.y < 0.14 or q.y > 0.34:
				continue
			if absf(q.x) < 0.0001 and q.y > center_y:
				center_y = q.y
				center_tone = pigments[i].get_luminance()
			elif absf(q.x) > 0.55:
				if q.y > edge_y:
					edge_y = q.y
					edge_tone = pigments[i].get_luminance()
				elif is_equal_approx(q.y, edge_y):
					edge_tone = minf(edge_tone, pigments[i].get_luminance())
		var height := center_y - edge_y
		var target := 0.050 if index == 1 else 0.016
		if not is_finite(height) or absf(height - target) > 0.0004:
			return _fail("Delivery bonnet changed its pressing or end joins (%d: %.4f m)." % [index, height])
		if index == 1 and center_tone - edge_tone < 0.10:
			return _fail("Delivery bonnet pressing lost its restrained center highlight")
	print("GSA_OTA_DELIVERY_BONNET_PRESS_PASS 3")
	return true


func _verify_delivery_front_bumper() -> bool:
	var body := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var mesh := body.mesh
	var original_envelope := AABB(Vector3(-0.95, -0.67, -1.888), Vector3(1.90, 1.594, 3.736))
	if mesh.get_surface_count() != 1 or mesh.get_faces().size() != (782 + 4 + 8 + 6 + 64 + DELIVERY_REAR_GUARD_TRIANGLES + DELIVERY_DOOR_HINGE_TRIANGLES + DELIVERY_SLIDE_GUIDE_TRIANGLES + DELIVERY_PLATE_RECESS_TRIANGLES + DELIVERY_FRONT_PLATE_TRIANGLES + DELIVERY_GRILLE_SLAT_TRIANGLES + DELIVERY_LENS_OPTICS_TRIANGLES + DELIVERY_UTILITY_MIRROR_TRIANGLES) * 3 or \
			not mesh.get_aabb().is_equal_approx(original_envelope):
		body.free()
		return _fail("Delivery bumper changed the original mesh envelope or triangle budget.")
	var data := mesh.surface_get_arrays(0)
	var vertices := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var pigments := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var uv2 := data[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var corners := Vector2i.ZERO
	var triangle_count := 0
	var plate_faces := 0
	var rear_faces := 0
	var loading_tread_faces := 0
	var grille_faces := 0
	for i in range(0, indices.size(), 3):
		var eligible := true
		var plate_eligible := true
		var rear_eligible := true
		var grille_eligible := true
		var grille_near := INF
		var grille_far := -INF
		var corner := -1
		for j in 3:
			var k := indices[i + j]
			var p := vertices[k]
			eligible = eligible and p.z < -1.69 and p.y >= -0.158 and p.y <= -0.037 and \
				uv[k].is_equal_approx(Glass.SOLID_UV) and uv2[k].is_equal_approx(Vector2.RIGHT)
			plate_eligible = plate_eligible and absf(p.x)<0.154 and p.y> -0.137 and p.y< -0.063 and \
				p.z>= -1.888 and p.z<= -1.873 and pigments[k] in [Color("#96968a"),Color("#c9c7b4"),Color("#424740")] and \
				uv2[k].is_equal_approx(Vector2.RIGHT)
			rear_eligible = rear_eligible and p.z > 1.822 and p.z <= 1.849 and p.y > -0.158 and p.y < -0.037 and \
				absf(p.x) < 0.721 and uv[k].is_equal_approx(Glass.SOLID_UV) and uv2[k].is_equal_approx(Vector2.RIGHT)
			grille_eligible = grille_eligible and absf(p.x) < 0.419 and p.y > 0.012 and p.y < 0.118 and \
				p.z > -1.881 and p.z < -1.867 and uv[k].is_equal_approx(Glass.SOLID_UV)
			grille_near = minf(grille_near, p.z)
			grille_far = maxf(grille_far, p.z)
			if absf(p.x) > 0.80 and p.z > -1.74 and p.z < -1.69 and signf(p.x) * normals[k].x > 0.55:
				corner = 0 if p.x < 0.0 else 1
		if grille_eligible and grille_far - grille_near > 0.010 and grille_far - grille_near < 0.012:
			grille_faces += 1
		if eligible and plate_eligible:
			plate_faces += 1
		elif eligible:
			triangle_count += 1
			if corner >= 0:
				corners[corner] += 1
		if rear_eligible:
			rear_faces += 1
			var n := normals[indices[i]]
			if n.dot(Vector3.UP) > 0.40 and n.dot(Vector3.BACK) > 0.45:
				loading_tread_faces += 1
	body.free()
	if grille_faces != 2:
		return _fail("The delivery grille lip must keep its two angled triangles.")
	if rear_faces != 4 or loading_tread_faces != 2:
		return _fail("The delivery van needs a folded loading tread in its original four rear bumper triangles.")
	if plate_faces != DELIVERY_FRONT_PLATE_TRIANGLES:
		return _fail("Need exactly four separate opaque front plate triangles.")
	if triangle_count != 4 or corners != Vector2i.ONE:
		return _fail("Expected four front bumper triangles with a tapered return at each fender.")
	print("Delivery bumper: left and right returns, single surface, including rear latch and paired wipers.")
	print("GSA_OTA_DELIVERY_MOLDED_BUMPER_PASS")
	print("GSA_OTA_DELIVERY_REAR_TREAD_PASS")
	print("GSA_OTA_DELIVERY_GRILLE_RETURN_PASS")
	return true


func _verify_delivery_rubber_guards() -> bool:
	for style in [VehicleArt.Style.DELIVERY, VehicleArt.Style.SEDAN,
			VehicleArt.Style.HATCHBACK, VehicleArt.Style.WAGON]:
		var body := VehicleArt.new().make_car(style, Color("#8a9986"))
		var data := body.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
		var tags: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var sides := Vector2i.ZERO
		var faces := Vector2i.ZERO
		for i in range(0, indices.size(), 3):
			var sampled := true
			for j in 3:
				var k := indices[i+j]
				var point := vertices[k]
				sampled = sampled and absf(point.x) > 0.665 and absf(point.x) < 0.90 \
					and point.y > -0.515 and point.y < -0.135 and point.z > 1.54 and point.z < 1.59 \
					and tags[k] == Vector2.RIGHT and absf(normals[k].z) > 0.97
			if sampled:
				sides[int(vertices[indices[i]].x > 0.0)] += 1
				faces[int(normals[indices[i]].z > 0.0)] += 1
		body.free()
		var expected := Vector2i(8,8) if style == VehicleArt.Style.DELIVERY else Vector2i.ZERO
		if sides != expected or faces != expected:
			return _fail("Only the delivery van gets the two sprung, doubled rubber flaps")
	print("GSA_OTA_DELIVERY_REAR_GUARDS_PASS")
	return true


func _verify_delivery_door_hinges() -> bool:
	var body := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var data := body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var groups := [0, 0, 0, 0]
	# The hinge plates and raised pins share the authored two-tone metal palette.
	var tones := [Color("#303833"), Color("#39423a"), Color("#697063"), Color("#555f51"),
		Color("#626c61"), Color("#5c655c"), Color("#b1b29b"), Color("#9ba18a")]
	for i in range(0, indices.size(), 3):
		var center := Vector3.ZERO
		for j in 3:
			center += points[indices[i + j]] / 3.0
		if center.z <= 1.719 or center.z >= 1.80 or absf(center.x) <= 0.46:
			continue
		# Keep the same four compact hinge envelopes, separating the
		# new metal palette from similarly shaded neighboring cargo trim.
		var lower := absf(center.x) > 0.473 and absf(center.x) < 0.581 \
			and center.y > 0.331 and center.y < 0.381 and center.z > 1.768 and center.z < 1.781
		var upper := absf(center.x) > 0.584 and absf(center.x) < 0.689 \
			and center.y > 0.700 and center.y < 0.750 and center.z > 1.738 and center.z < 1.750
		if not (lower or upper):
			continue
		var relevant := true
		for j in 3:
			var shade := colors[indices[i + j]]
			if not tones.any(func(tone: Color) -> bool:
					return absf(shade.r - tone.r) + absf(shade.g - tone.g) + absf(shade.b - tone.b) < 0.016):
				relevant = false
				break
		if not relevant:
			continue
		for j in 3:
			var point := points[indices[i + j]]
			var lamp_edge := lerpf(0.747, 0.690, inverse_lerp(0.264, 0.860, point.y)) - 0.125
			if point.y <= 0.664 and absf(point.x) >= lamp_edge - 0.010:
				body.free()
				return _fail("A lower cargo hinge overlapped the original rear lamps.")
		groups[int(center.x > 0.0) * 2 + int(center.y > 0.6)] += 1
	body.free()
	if groups != [4, 4, 4, 4]:
		return _fail("The two rear doors need four compact hinge plates, clear of both lamps.")
	print("GSA_OTA_DELIVERY_REAR_HINGES_PASS")
	return true


func _verify_delivery_utility_tail() -> bool:
	var body := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var data := body.mesh.surface_get_arrays(0)
	var vertices := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var masks := data[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var upper_amber := [0.0, 0.0]
	var lower_amber := [1.0, 1.0]
	var faces := [Vector2i.ZERO, Vector2i.ZERO, Vector2i.ZERO, Vector2i.ZERO]
	for i in range(0, indices.size(), 3):
		var k := indices[i]
		var braking := colors[k].a < 0.01
		if not braking and (absf(masks[k].y) != 0.25 or vertices[k].z < 1.6):
			continue
		var side := signf(vertices[k].x)
		var normal := normals[k]
		var rear := normal.z > 0.95
		var side_return := normal.x * side > 0.95
		var lower := 0.306 if braking else 0.531
		var upper := 0.524 if braking else 0.664
		for j in 3:
			var at := indices[i + j]
			var p := vertices[at]
			var rgb := colors[at]
			var expected_mask := Vector2(1.0, 0.0 if braking else side * 0.25)
			var correct_tag := masks[at] == expected_mask and (rgb == Color("#a3463600") if braking else rgb.a == 1.0)
			if signf(p.x) != side or absf(p.x) < 0.55 or p.z < 1.63 or p.z > 1.78 or \
					p.y < lower - 0.0001 or p.y > upper + 0.0001 or not correct_tag or \
					not uv[at].is_equal_approx(Glass.SOLID_UV) or not (rear or side_return):
				body.free()
				return _fail("Invalid delivery lamp vertex: %s." % [[braking, side, p, masks[at], expected_mask, rgb, normal, uv[at], correct_tag]])
			if not braking:
				var flank := int(side > 0.0)
				if absf(p.y - upper) < 0.0001:
					upper_amber[flank] = maxf(upper_amber[flank], rgb.r)
				else:
					lower_amber[flank] = minf(lower_amber[flank], rgb.r)
		var slot := (0 if braking else 2) + (0 if side < 0.0 else 1)
		faces[slot] += Vector2i(1, 0) if rear else Vector2i(0, 1)
	body.free()
	for count: Vector2i in faces:
		if count != Vector2i(2, 2):
			return _fail("Expected rear and side lens quads at both cargo corners, in both colors.")
	for flank in 2:
		if upper_amber[flank] - lower_amber[flank] < 0.17:
			return _fail("The molded amber lens needs its visible top-to-bottom tint on both corners.")
	print("Delivery utility tail: both red and amber stacks wrap the cargo corners.")
	print("GSA_OTA_DELIVERY_UTILITY_TAIL_PASS")
	return true


func _verify_delivery_steel_rims() -> bool:
	var body := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var data := body.mesh.surface_get_arrays(0)
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var dark := Color("#606660")
	var bright := Color("#b1b3a7")
	var triangles := 0
	for i in range(0, indices.size(), 3):
		var corners := 0
		var centers := 0
		for j in 3:
			var k := indices[i + j]
			var r := uv[k].distance_to(RIM_ORIGIN)
			if r > 0.188:
				continue
			corners += 1
			centers += int(r < 0.001)
			var expected := bright if r < 0.001 else dark
			if colors[k] != expected:
				body.free()
				return _fail("The delivery rim needs a darker steel face and brighter hub.")
		if corners == 0:
			continue
		if corners != 3 or centers != 1:
			body.free()
			return _fail("A delivery rim color escaped its rotating fan.")
		triangles += 1
	body.free()
	if triangles != 48:
		return _fail("Delivery wheels changed their rotating fan count.")
	print("Delivery steel rims: 48 gradient-colored fan triangles, unchanged rotating UVs.")
	print("GSA_OTA_DELIVERY_STEEL_RIMS_PASS")
	return true


func _verify_sedan_door_moulding() -> bool:
	var families := 0
	for sample: Array in [[Color("#667782"), false], [Color("#a58a4d"), true]]:
		var car := VehicleArt.make_fleet_car(VehicleArt.Style.SEDAN, sample[0], sample[1])
		var mesh := car.mesh
		var arrays := mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var sides := {}
		var height_rows := [Vector2(.081,.091),Vector2(.092,.102),Vector2(.136,.129),Vector2(.150,.142)]
		var swatches := [Color("#353a34"),Color("#4b5147"),Color("#777e6b"),Color("#737a69")]
		for offset in range(0, indices.size(), 3):
			var corners := 0
			var side := 0
			for local in 3:
				var index := indices[offset + local]
				var v := points[index]
				if absf(v.x) < 0.88 or v.y < 0.078 or v.y > 0.151 \
						or not (is_equal_approx(v.z, -0.81) or is_equal_approx(v.z, 0.83)):
					continue
				corners += 1
				side = int(signf(v.x))
				var row := -1
				for r in 4:
					var y:float=height_rows[r].x if v.z<0 else height_rows[r].y
					if is_equal_approx(v.y,y):row=r;break
				if row<0:
					car.free();return _fail("Unexpected sedan moulding height")
				var expected:Color=swatches[row]
				if not tags[index].is_equal_approx(VehicleArt.SHELL_TAG) \
						or absf(colors[index].get_luminance() - expected.get_luminance()) > 0.007 \
						or absf(v.x) > 0.899:
					car.free()
					return _fail("Sedan moulding lost its capped finish or fitting.")
			if corners == 3:
				sides[side] = int(sides.get(side, 0)) + 1
		if mesh.get_surface_count() != 1 or sides != {-1: 6, 1: 6}:
			car.free()
			return _fail("Each side needs one sedan moulding in the existing surface.")
		car.free()
		families += 1
	print("GSA_OTA_SEDAN_DOOR_MOULDING_PASS ", families)
	return true


func _verify_sedan_arch_tints() -> bool:
	for style: Array in [[Color("#667782"), false], [Color("#a58a4d"), true]]:
		var paint: Color = style[0]
		var body := VehicleArt.make_fleet_car(VehicleArt.Style.SEDAN, paint, style[1])
		var data := body.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var tones: PackedColorArray = data[Mesh.ARRAY_COLOR]
		var plain := paint.darkened(0.11)
		var edge_top := VehicleArt.HUB_Y + VehicleArt.ARCH_RADIUS
		var tint := VehicleArt._sedan_arch_return(Vector3(0.0, edge_top, 1.2), plain)
		var seen := {}
		for i in points.size():
			var point := points[i]
			if absf(absf(point.z) - 1.2) < 0.0001 and absf(point.y - edge_top) < 0.0001 \
					and absf(point.x) > 0.77 \
					and Vector3(tones[i].r, tones[i].g, tones[i].b).distance_to(Vector3(tint.r, tint.g, tint.b)) < 0.007:
				seen[Vector2(signf(point.x), signf(point.z))] = true
		body.free()
		if seen.size() != 4 or tint.get_luminance() >= plain.get_luminance() - 0.10 \
				or VehicleArt._sedan_arch_return(Vector3(0.0, edge_top, 0.0), plain) != plain:
			return _fail("Both sedan finishes should shade all four arch crowns but leave the sill unchanged.")
	print("GSA_OTA_SEDAN_ARCH_TINTS_PASS")
	return true


func _verify_delivery_arch_returns() -> bool:
	var paint := Color("#8a9986")
	var body := VehicleArt.make_fleet_car(VehicleArt.Style.DELIVERY, paint)
	var data := body.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var tones: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var plain := paint.lerp(Color("#3a5e62"), 0.69).darkened(0.11)
	var edge_top := VehicleArt.HUB_Y + VehicleArt.ARCH_RADIUS
	var lining := VehicleArt._delivery_arch_return(Vector3(0.0, edge_top, 1.2), plain)
	var accepted := {}
	for i in points.size():
		var point := points[i]
		if absf(absf(point.z) - 1.2) < 0.0001 and absf(point.y - edge_top) < 0.0001 \
				and absf(point.x) > 0.77 \
				and Vector3(tones[i].r, tones[i].g, tones[i].b).distance_to(Vector3(lining.r, lining.g, lining.b)) < 0.007:
			accepted[Vector2(signf(point.x), signf(point.z))] = true
	body.free()
	if accepted.size() != 4 or lining.get_luminance() >= plain.get_luminance() - 0.09 \
			or VehicleArt._delivery_arch_return(Vector3(0.0, edge_top, 0.0), plain) != plain:
		return _fail("The delivery van needs four shaded arch crowns with the rocker paint retained")
	print("GSA_OTA_DELIVERY_ARCH_RETURN_PASS")
	return true


func _verify_delivery_windshield_tint() -> bool:
	for style: int in [VehicleArt.Style.SEDAN, VehicleArt.Style.HATCHBACK,
			VehicleArt.Style.WAGON, VehicleArt.Style.DELIVERY]:
		var body := VehicleArt.new().make_car(style, Color("#8a9986"))
		var arrays := body.mesh.surface_get_arrays(0)
		body.free()
		var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
		var upper := 0
		var lower := 0
		var top_y := Glass.texcoord(Glass.Pane.FRONT, Vector2.ZERO).y
		var low_y := Glass.texcoord(Glass.Pane.FRONT, Vector2.ONE).y
		for i in uv.size():
			if not (uv[i].x < 0.25 and uv[i].y < 0.25):
				continue
			var tint := colors[i].to_html(false)
			if is_equal_approx(uv[i].y, top_y):
				if tint != ("bccec6" if style == VehicleArt.Style.DELIVERY else "ffffff"):
					return _fail("Only the delivery van's upper windshield gets a light tint")
				upper += 1
			elif is_equal_approx(uv[i].y, low_y):
				if tint != "ffffff":
					return _fail("Keep the lower windshield and driver area clear")
				lower += 1
		if upper < 2 or lower < 2:
			return _fail("Keep the original windshield UV bounds")
	print("GSA_OTA_DELIVERY_WINDSHIELD_TINT_PASS")
	return true


func _verify_delivery_window_gaskets() -> bool:
	var tile: Rect2i = Glass.DELIVERY_GASKET
	var atlas: Image = Glass.atlas().get_image()
	var center := atlas.get_pixelv(tile.get_center())
	var corner := atlas.get_pixelv(tile.position + Vector2i(2, 2))
	if center.r < 0.98 or corner.r > 0.55:
		return _fail("Moving van gaskets need a soft dark corner and neutral center.")
	for style: int in [VehicleArt.Style.SEDAN, VehicleArt.Style.HATCHBACK,
			VehicleArt.Style.WAGON, VehicleArt.Style.DELIVERY]:
		var body := VehicleArt.new().make_car(style, Color("#8a9986"))
		var data := body.mesh.surface_get_arrays(0)
		var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		var points := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
		var hits := 0
		for k in range(0, indices.size(), 3):
			var marked := 0
			var rear := 0
			for axis in 3:
				var v := indices[k + axis]
				if tile.has_point(Vector2i(uv[v] * Glass.ATLAS_SIZE)):
					marked += 1
				if points[v].z > 1.70 and points[v].y > 0.45:
					rear += 1
			if marked == 0:
				continue
			if marked != 3 or rear != 3:
				body.free()
				return _fail("A moving van gasket UV left the rear window pair.")
			hits += 1
		body.free()
		if hits != (4 if style == VehicleArt.Style.DELIVERY else 0):
			return _fail("Only the four original rear-window triangles may sample the gasket.")
	print("GSA_OTA_DELIVERY_WINDOW_GASKETS_PASS")
	return true


func _verify_delivery_vent_window_scope() -> bool:
	var body := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var arrays := body.mesh.surface_get_arrays(0)
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var xyz := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var glass := Rect2(Vector2(66.0, 2.0), Vector2(28.0, 28.0))
	var left := 0
	var right := 0
	for i in range(0, indices.size(), 3):
		var count := 0
		var side := signf(xyz[indices[i]].x)
		for j in 3:
			var at := indices[i + j]
			var p := uv[at] * 128.0
			if absf(normals[at].x) <= 0.98 or p.x < glass.position.x or p.x > glass.end.x \
					or p.y < glass.position.y or p.y > glass.end.y:
				continue
			var from_front := (p.x - glass.position.x) / glass.size.x
			if side < 0.0:
				from_front = 1.0 - from_front
			if signf(xyz[at].x) != side or \
					(from_front < 0.5 and xyz[at].z > -0.40) or \
					(from_front >= 0.5 and xyz[at].z < -0.10):
				body.free()
				return _fail("The vent divider must face the front on both side panes.")
			count += 1
		if count != 0 and count != 3:
			body.free()
			return _fail("The vent divider cannot cross a cab glass boundary.")
		if count == 3:
			if side < 0.0:
				left += 1
			else:
				right += 1
	body.free()
	if left != 2 or right != 2:
		return _fail("Exactly two original triangles per door may receive the vent divider.")
	print("GSA_OTA_DELIVERY_VENT_SCOPE_PASS 4")
	return true


func _verify_delivery_rear_panels() -> bool:
	var base := Color("#8a9986")
	var panel := base.lerp(Color("#bab29c"), 0.69)
	var panel_shadow := panel.darkened(0.18)
	var car := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, base)
	var arrays := car.mesh.surface_get_arrays(0)
	var positions := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var coords := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var counts := Vector2i.ZERO
	var valid := true
	for i in range(0, indices.size(), 3):
		var marked := 0
		var shades := 0
		var door := -1
		for j in 3:
			var k := indices[i + j]
			var col := colors[k]
			var paint_match := maxf(absf(col.r - panel.r), maxf(absf(col.g - panel.g), absf(col.b - panel.b))) <= 1.0 / 255.0
			var shade_match := maxf(absf(col.r - panel_shadow.r),
				maxf(absf(col.g - panel_shadow.g), absf(col.b - panel_shadow.b))) <= 1.0 / 255.0
			if not paint_match and not shade_match:
				continue
			shades += int(shade_match)
			marked += 1
			var v := positions[k]
			var side := int(v.x > 0.0)
			valid = valid and (door < 0 or door == side) and col.a == 1.0 and normals[k].z > 0.99 and 				coords[k].is_equal_approx(Glass.SOLID_UV) and absf(v.x) > 0.050 and absf(v.x) < 0.700 and 				v.y > 0.36 and v.y < 0.79 and v.z > 1.70 and v.z < 1.77
			door = side
		valid = valid and (marked == 0 or marked == 3)
		if marked == 3:
			valid = valid and shades > 0 and shades < 3
			counts[door] += 1
	car.free()
	if not valid or counts != Vector2i(2, 2):
		return _fail("Delivery rear wear needs two opaque triangles per door, off the central seam.")
	print("Delivery doors: graduated inset paint on four existing barn-door triangles.")
	print("GSA_OTA_DELIVERY_REAR_PANELS_PASS")
	return true


func _verify_delivery_front_wipers() -> bool:
	var van := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var arrays := van.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var uv2 := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	van.free()
	var counts := Vector4i.ZERO
	for i in range(0, indices.size(), 3):
		var hits := Vector2i.ZERO
		var center_x := 0.0
		for j in 3:
			var k := indices[i + j]
			var tone := colors[k].to_html(false)
			if tone != "454c44" and tone != "2e3531":
				continue
			var p := vertices[k]
			if p.y < 0.385 or p.y > 0.540 or absf(p.x) > 0.61 or p.z > -1.02 or p.z < -1.19 or \
					normals[k].dot(Vector3(0, 0.605, -0.610).normalized()) < 0.999 or colors[k].a != 1.0 or \
					not uv[k].is_equal_approx(Glass.SOLID_UV) or uv2[k] != Vector2.RIGHT:
				return _fail("Wiper escaped the low windshield or its opaque sprung shell.")
			hits[0 if tone == "454c44" else 1] += 1
			center_x += p.x / 3.0
		if hits == Vector2i(3, 0):
			counts[0 if center_x < 0.0 else 2] += 1
		elif hits == Vector2i(0, 3):
			counts[1 if center_x < 0.0 else 3] += 1
		elif hits != Vector2i.ZERO:
			return _fail("A windshield wiper material leaked beyond a full triangle.")
	if counts != Vector4i(2, 2, 2, 2):
		return _fail("Expected one arm and blade on each side of the windshield.")
	print("GSA_OTA_DELIVERY_FRONT_WIPERS_PASS paired arms and blades")
	return true


func _verify_delivery_cargo_latch() -> bool:
	var van := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var arrays := van.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var uv2 := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	van.free()
	# The two latch pieces have four authored corner shades each.
	# Require both complete triangles and the original winding/indices:
	# the shared diagonal uses corners 0 and 2 twice.
	var palettes := [["2e3733", "343e38", "686c5e", "595e54"],
		["697068", "73796c", "c0c1ad", "b1b3a0"]]
	var occurrences := {}
	var counts := Vector2i.ZERO
	for i in range(0, indices.size(), 3):
		var hits := Vector2i.ZERO
		for corner in range(3):
			var k := indices[i + corner]
			var tone := colors[k].to_html(false)
			var material_index := 0 if tone in palettes[0] else (1 if tone in palettes[1] else -1)
			if material_index < 0:
				continue
			occurrences[tone] = occurrences.get(tone, 0) + 1
			var v := vertices[k]
			if v.x <= 0.10 or v.x >= 0.33 or v.y <= 0.41 or v.y >= 0.50 or \
					v.z <= 1.75 or v.z >= 1.80 or normals[k].z < 0.99 or colors[k].a != 1.0 or \
					not uv[k].is_equal_approx(Glass.SOLID_UV) or uv2[k] != Vector2.RIGHT:
				return _fail("The cargo latch escaped the rear leaf or detached from opaque chassis art.")
			hits[material_index] += 1
		if hits == Vector2i(3, 0):
			counts.x += 1
		elif hits == Vector2i(0, 3):
			counts.y += 1
		elif hits != Vector2i.ZERO:
			return _fail("Cargo latch materials must each cover whole triangles.")
	if counts != Vector2i(2, 2):
		return _fail("Expected one latch base and lever, two triangles apiece.")
	for palette in palettes:
		for k in 4:
			if occurrences.get(palette[k], 0) != (2 if k % 2 == 0 else 1):
				return _fail("Expected the original four shaded corners on each latch piece.")
	print("GSA_OTA_DELIVERY_CARGO_LATCH_PASS one sprung latch on the right door")
	return true


func _verify_delivery_slider_handles() -> bool:
	var van := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var arrays := van.mesh.surface_get_arrays(0)
	van.free()
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var tags := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var backing := ["292f2a", "303832", "8a8d7a", "71776a"]
	var lever := "b5b8a4"
	var occurrence := [{}, {}]
	var count := Vector4i.ZERO
	for i in range(0, indices.size(), 3):
		var window := -1
		var hits := 0
		for c in 3:
			var k := indices[i+c]
			var ink := colors[k].to_html(false)
			if ink not in backing and ink != lever:
				continue
			var v := vertices[k]
			var side := signf(v.x)
			if absf(v.x) < 0.67 or absf(v.x) > 0.76 or v.y <= 0.405 or v.y >= 0.474 \
					or v.z < 0.40 or v.z > 0.77 or normals[k].x * side < 0.887 or normals[k].x * side > 0.896 \
					or normals[k].y < 0.447 or normals[k].y > 0.461 \
					or tags[k] != Vector2.RIGHT or not uv[k].is_equal_approx(Glass.SOLID_UV) or colors[k].a != 1.0:
				return _fail("Cargo slider handle overlapped the freight badge or left the fixed side panel")
			var side_index := 0 if side < 0.0 else 1
			occurrence[side_index][ink] = occurrence[side_index].get(ink, 0) + 1
			var slot := side_index * 2 + (0 if ink in backing else 1)
			if hits > 0 and window != slot:
				return _fail("Cargo handle face mixed its backing and lever")
			window = slot
			hits += 1
		if hits != 0 and hits != 3:
			return _fail("Cargo handle color escaped the full face")
		if window >= 0:
			count[window] += 1
	if count != Vector4i(2, 1, 2, 1):
		return _fail("Each side needs two handle backing triangles and one lever")
	for side_index in 2:
		for shade in 4:
			if occurrence[side_index].get(backing[shade], 0) != (2 if shade % 2 == 0 else 1):
				return _fail("Expected all four backing corner shades on each side")
		if occurrence[side_index].get(lever, 0) != 3:
			return _fail("Expected one full lever triangle per side")
	print("GSA_OTA_DELIVERY_SLIDER_HANDLES_PASS paired latch inserts below freight marks")
	return true


func _verify_delivery_slide_guide() -> bool:
	var model := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, Color("#8a9986"))
	var arrays := model.mesh.surface_get_arrays(0)
	model.free()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var counts := Vector2i.ZERO
	var colours_per_side := [{}, {}]
	for at in range(0, indices.size(), 3):
		var hits := 0
		var side := -1
		for corner in 3:
			var i := indices[at + corner]
			var ink := colours[i].to_html(false)
			if ink not in ["79796b", "39403a", "595d50"]:
				continue
			var point := vertices[i]
			var current := int(point.x > 0.0)
			if (side != -1 and side != current) or absf(point.x) < 0.670 or absf(point.x) > 0.684 \
					or point.y < 0.740 or point.y > 0.792 or point.z < 0.995 or point.z > 1.580 \
					or normals[i].x * signf(point.x) < 0.96 or colours[i].a != 1.0 \
					or not uv[i].is_equal_approx(Glass.SOLID_UV) or tags[i] != Vector2.RIGHT:
				return _fail("The moving delivery guide escaped the flange above the freight mark")
			side = current
			colours_per_side[side][ink] = true
			hits += 1
		if hits == 3:
			counts[side] += 1
		elif hits != 0:
			return _fail("Guide pigment bled into an existing face")
	if counts != Vector2i(4, 4) or colours_per_side[0].size() != 3 or colours_per_side[1].size() != 3:
		return _fail("Each slide guide needs a channel and an opaque two-face lip")
	print("GSA_OTA_DELIVERY_SLIDE_GUIDE_PASS 8")
	return true


func _verify_delivery_cargo_panels() -> bool:
	var paint := Color("#8a9986")
	var panel := paint.lerp(Color("#b9b2a2"), 0.63)
	var lower := panel.lerp(Color("#8a816d"), 0.22)
	var upper := panel.lightened(0.11)
	var body := VehicleArt.new().make_car(VehicleArt.Style.DELIVERY, paint)
	var mesh := body.mesh
	if mesh.get_surface_count() != 1 or mesh.get_faces().size() != (782 + 4 + 8 + 6 + 64 + DELIVERY_REAR_GUARD_TRIANGLES + DELIVERY_DOOR_HINGE_TRIANGLES + DELIVERY_SLIDE_GUIDE_TRIANGLES + DELIVERY_PLATE_RECESS_TRIANGLES + DELIVERY_FRONT_PLATE_TRIANGLES + DELIVERY_GRILLE_SLAT_TRIANGLES + DELIVERY_LENS_OPTICS_TRIANGLES + DELIVERY_UTILITY_MIRROR_TRIANGLES) * 3:
		body.free()
		return _fail("Delivery panels left the single surface budget including latch and wipers.")
	var data := mesh.surface_get_arrays(0)
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var vertex := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normal := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var counts := Vector2i.ZERO
	var highest := Vector2.ZERO
	var outermost := Vector2.ZERO
	for i in range(0, indices.size(), 3):
		var found := 0
		var side := 0
		for j in 3:
			var k := indices[i + j]
			var c := colors[k]
			var low_delta := maxf(absf(c.r - lower.r), maxf(absf(c.g - lower.g), absf(c.b - lower.b)))
			var high_delta := maxf(absf(c.r - upper.r), maxf(absf(c.g - upper.g), absf(c.b - upper.b)))
			if minf(low_delta, high_delta) > 1.0 / 255.0 or c.a != 1.0:
				continue
			if (vertex[k].y < 0.60 and low_delta > 1.0 / 255.0) or (vertex[k].y >= 0.60 and high_delta > 1.0 / 255.0):
				body.free()
				return _fail("The original cargo press needs a darker lower edge and lighter upper edge.")
			found += 1
			side = 0 if vertex[k].x < 0.0 else 1
			highest[side] = maxf(highest[side], vertex[k].y)
			outermost[side] = maxf(outermost[side], absf(vertex[k].x))
			if absf(normal[k].x) < 0.99 or not uv[k].is_equal_approx(Glass.SOLID_UV) or \
					vertex[k].y < 0.46 or vertex[k].y > 0.77 or vertex[k].z < 0.10 or vertex[k].z > 1.68:
				body.free()
				return _fail("Delivery flank color bled into windows, wheels, front or barn doors.")
		if found > 0 and found != 3:
			body.free()
			return _fail("A cargo panel triangle straddled the solid side finish.")
		counts[side] += int(found == 3)
	body.free()
	if counts != Vector2i(2, 2):
		return _fail("Expected two opaque steel triangles on each side of the delivery van.")
	if not highest.is_equal_approx(Vector2(0.726466, 0.726466)) or \
			not outermost.is_equal_approx(Vector2(0.695047, 0.695047)):
		return _fail("Both cargo flanks need the recessed pressed steel head without moving the outer body")
	print("GSA_OTA_DELIVERY_CARGO_PRESS_PASS")
	print("Delivery cargo sides: two painted triangles per flank, single surface.")
	print("GSA_OTA_DELIVERY_CARGO_PANEL_PAINT_PASS")
	return true


func _verify_sky_cue_pane_mask() -> bool:
	for style in 4:
		var mesh_instance := VehicleArt.new().make_car(style, Color("#6c7264"))
		var data := mesh_instance.mesh.surface_get_arrays(0)
		var pos := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
		var uv2 := data[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
		var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
		var panes := [0, 0, 0, 0]
		for i in range(0, indices.size(), 3):
			var band := -1
			var count := 0
			for j in range(3):
				var k := indices[i + j]
				if uv[k].y >= 0.25:
					continue
				var cell := int(floor(uv[k].x * 4.0))
				if pos[k].y < 0.32 or not uv2[k].is_equal_approx(Vector2.RIGHT) or 						(cell != band and band != -1) or cell < 0 or cell > 3 or 						Glass.is_hood_texcoord(uv[k]) or Glass.door_tile(uv[k]) != -1:
					mesh_instance.free()
					return _fail("Glass cue reached an unglazed or cross-tile vertex")
				count += 1
				band = cell
			if count != 0 and count != 3:
				mesh_instance.free()
				return _fail("Glass cue cut across a mesh triangle")
			if count == 3:
				panes[band] += 1
		print("Glass-only style ", style, " pane triangle counts ", panes, " out of ", indices.size() / 3)
		var expected := [[2, 2, 4, 4], [2, 2, 4, 4], [2, 2, 4, 8], [2, 0, 4, 0]]
		if panes != expected[style]:
			mesh_instance.free()
			return _fail("Glass-only triangle coverage changed")
		mesh_instance.free()
	print("GSA_OTA_SKY_CUE_GLASS_ONLY_PASS")
	return true


func _verify_art(car: CharacterBody3D, side: int) -> bool:
	var collider := car.find_children("*", "CollisionShape3D", false, false)
	if collider.size() != 1:
		return _fail("Traffic art changed the number of physics colliders")
	var bounds := (collider[0].shape as BoxShape3D).size
	if not bounds.is_equal_approx(CAR_COLLIDER) or not collider[0].transform.is_equal_approx(Transform3D.IDENTITY):
		return _fail("Traffic art moved or resized the route collider")
	var body := car.get_node_or_null(BODY_NAMES[side]) as MeshInstance3D
	if body == null or body.mesh.get_surface_count() != 1 or 			car.find_children("*", "MeshInstance3D", true, false).size() != 1:
		return _fail("Use only one batched surface for each traffic silhouette")
	if not _verify_paint_finish(body) or not _verify_glass(body, side == 0) or not _verify_door_panels(body, side == 0):
		return false
	if side == 0 and (not _verify_hatch_crown(body) or not _verify_hatch_front(body) or
			not _verify_hatch_bumper(body) or not _verify_compact_sill(body) or not _verify_compact_rub_strip(body) or
			not _verify_compact_center_posts(body) or not _verify_compact_backlight_rake(body) or
			not _verify_compact_rear_wiper(body) or not _verify_hatch_rear_apron(body)
			or not _verify_hatch_release(body) or not _verify_hatch_liftgate(body) or not _verify_steel_hubs(body, true)):
		return false
	if not _verify_rocker_weathering(body, side == 0):
		return false
	if not _verify_taillight_returns(body, side == 0):
		return false
	if not _verify_door_mirrors(body, side == 0):
		return false
	if not _verify_pressed_shoulders(body):
		return false
	if side == 1 and (not _verify_sedan_front_bumper(body) or not _verify_sedan_radiator_mouth(body) or \
			not _verify_sedan_hood(body) or not _verify_sedan_roof_crown(body) or \
			not _verify_sedan_tail_panel(body) or not _verify_sedan_rear_bumper(body) or not _verify_steel_hubs(body, false) \
			or not _verify_sedan_sill_finish() or not _verify_sedan_front_wipers(body)):
		return false
	var taxi := (car as AmbientCar).taxi_finish
	if taxi != (side == 1):
		return _fail("Only the eastbound sedan should carry the taxi finish")
	var vertices := body.mesh.get_faces()
	# Five sign casing quads and eight glyph strokes on each end face.
	var taxi_triangles := (42 + 40) if taxi else 0
	if vertices.size() / 3 != SHELL_TRIANGLES[side] + taxi_triangles:
		return _fail("Traffic trim changed the silhouette triangle count")
	var bbox := body.mesh.get_aabb()
	var roof_limit := 0.831 if taxi else (0.825 if side == 0 else 0.78)
	if bbox.position.y < -0.672 or bbox.position.y > -0.668 or 			bbox.end.y > roof_limit or bbox.size.x > 1.92 or bbox.size.z > 3.97:
		return _fail("Traffic art penetrates the road or exceeds the geometry budget")
	var rear_roof_edge := -INF
	for v in vertices:
		if v.y > 0.57:
			rear_roof_edge = maxf(rear_roof_edge, v.z)
	if (side == 0 and rear_roof_edge < 1.25) or (side == 1 and rear_roof_edge > 0.96):
		return _fail("Hatchback and notchback roofs no longer differ in side silhouette")
	print("%s: %d triangles, one surface; upper rear profile reaches %.3f m." %
		[body.name, vertices.size() / 3, rear_roof_edge])
	return true


func _verify_sedan_front_wipers(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var positions := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var roles := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var count := Vector4i.ZERO
	var expected_normal := Vector3(0, 0.5, -0.391).normalized()
	for i in range(0, indices.size(), 3):
		var hits := Vector2i.ZERO
		var x := 0.0
		for j in 3:
			var k := indices[i + j]
			var tone := colors[k].to_html(false)
			if tone != "494d45" and tone != "252b28":
				continue
			var v := positions[k]
			var glass_z := lerpf(-1.08, -0.58, inverse_lerp(0.274, 0.665, v.y))
			var gap := glass_z - v.z
			if absf(v.x) > 0.59 or v.y < 0.310 or v.y > 0.425 or gap < 0.004 or gap > 0.009 \
					or normals[k].dot(expected_normal) < 0.999 or colors[k].a != 1.0 \
					or not uv[k].is_equal_approx(Glass.SOLID_UV) or roles[k] != VehicleArt.SHELL_TAG:
				return _fail("Sedan wiper escaped the original lower windshield and sprung shell.")
			hits[0 if tone == "494d45" else 1] += 1
			x += v.x
		if hits == Vector2i(3, 0):
			count[0 if x < 0.0 else 2] += 1
		elif hits == Vector2i(0, 3):
			count[1 if x < 0.0 else 3] += 1
		elif hits != Vector2i.ZERO:
			return _fail("A sedan front wiper finish escaped its triangle.")
	if count != Vector4i(2, 2, 2, 2):
		return _fail("Expected two low, separate windshield arms and blades.")
	print("GSA_OTA_SEDAN_COWL_WIPERS_PASS")
	return true


func _verify_sedan_roof_crown(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var tags := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var roof_value := Vector2(INF, -INF)
	var roof_corner_count := 0
	var crown := 0.0
	var corners := {}
	for at in indices:
		if tags[at] != VehicleArt.SEDAN_ROOF_TAG:
			continue
		var v := vertices[at]
		var value := colors[at].get_luminance()
		roof_value = Vector2(minf(roof_value.x, value), maxf(roof_value.y, value))
		if absf(v.x) > 0.61001 or v.z < -0.58001 or v.z > 0.74001 or normals[at].y < 0.95:
			return _fail("Sedan crown must stay over the original cabin with smooth upward normals")
		var at_outer_side := absf(absf(v.x) - 0.61) < 0.00001
		var at_outer_end := absf(v.z + 0.58) < 0.00001 or absf(v.z - 0.74) < 0.00001
		if (at_outer_side or at_outer_end) and absf(v.y - 0.665) > 0.00001:
			return _fail("Sedan crown moved a roof-to-glass seam")
		if at_outer_side and at_outer_end:
			corners[Vector2(v.x, v.z)] = true
		roof_corner_count += 1
		crown = maxf(crown, v.y - 0.665)
	if roof_corner_count != 72 or corners.size() != 4 or absf(crown - 0.061) > 0.00001:
		return _fail("Sedan crown must blend through 24 faces from all four original glass corners")
	if roof_value.y > 0.43 or roof_value.y - roof_value.x < 0.025:
		return _fail("The sedan's charcoal hardtop must remain darker than the body and retain a shaded crown")
	print("GSA_OTA_SEDAN_CHARCOAL_HARDTOP_PASS")
	print("GSA_OTA_SEDAN_CROWN_PASS")
	return true


func _verify_steel_hubs(body: MeshInstance3D, hatch: bool) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var roles := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var tints := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var sectors: Dictionary[Vector2i, int] = {}
	for index in indices:
		var point := points[index]
		if (uv[index].distance_to(RIM_ORIGIN) > Glass.RIM_UV_RADIUS + 0.001
				or roles[index].x != 0.0):
			continue
		var centered := uv[index].is_equal_approx(RIM_ORIGIN)
		var expected_x := (0.929 if hatch else 0.930) if centered else 0.941
		if absf(absf(point.x) - expected_x) > 0.00001:
			return _fail("Wheel hub depth or original rim changed.")
		var center := Color("#a7a89a") if hatch else Color("#a8a796")
		var rim := Color("#626962") if hatch else Color("#7b8278")
		var expected := center if centered else rim
		if not tints[index].is_equal_approx(expected):
			return _fail("Traffic hubs need the authored steel dishes and lighter centers.")
		var wheel := Vector2i(1 if point.x > 0.0 else -1, 1 if point.z > 0.0 else -1)
		sectors[wheel] = sectors.get(wheel, 0) + 1
	if sectors.size() != 4:
		return _fail("All four hub faces must stay on the original mesh.")
	for count in sectors.values():
		if count != 3 * (HATCH_WHEEL_SEGMENTS if hatch else SEDAN_WHEEL_SEGMENTS):
			return _fail("Each hub must keep its exact authored fan triangle count.")
	print("GSA_OTA_COMPACT_STEEL_HUBS_PASS" if hatch else "GSA_OTA_SEDAN_STEEL_HUBS_PASS")
	return true


func _verify_compact_backlight_rake(body: MeshInstance3D) -> bool:
	var a := body.mesh.surface_get_arrays(0)
	var points := a[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var uv := a[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	for side: float in [-1.0, 1.0]:
		var lower := Vector3(INF, INF, INF)
		var upper := Vector3(-INF, -INF, -INF)
		for i in points.size():
			var p := points[i]
			if p.x * side <= 0.1 or uv[i].y >= 0.25 or floori(uv[i].x * 4.0) != Glass.Pane.REAR:
				continue
			if p.y < lower.y:
				lower = p
			if p.y > upper.y:
				upper = p
		var slope := rad_to_deg(atan2(upper.y - lower.y, lower.z - upper.z))
		if not is_finite(slope) or slope < 51.5 or slope > 54.5 or lower.y < 0.32:
			return _fail("The compact needs a raked glass band above its painted rear deck.")
	return true


func _verify_compact_rear_wiper(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var tags := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var triangles := 0
	var span := Vector2(INF, -INF)
	for i in range(0, indices.size(), 3):
		var matches := 0
		for corner in 3:
			var k := indices[i + corner]
			var v := vertices[k]
			# Residual relative to the lower band of the measured rear pane.
			var z := lerpf(1.6472, 1.3643, inverse_lerp(0.3342, 0.69679, v.y))
			var depth := v.z - z
			if absf(v.x) >= 0.30 or v.y < 0.314 or v.y > 0.46 or depth < 0.006 or depth > 0.015:
				continue
			if normals[k].z <= 0.0 or tags[k] != Vector2.RIGHT or not uv[k].is_equal_approx(Glass.SOLID_UV):
				return _fail("The rear wiper must face the rear on the opaque, chassis-following shell.")
			span = Vector2(minf(span.x, v.x), maxf(span.y, v.x))
			matches += 1
		if matches == 3:
			triangles += 1
		elif matches != 0:
			return _fail("A rear wiper triangle straddles the lower glass band.")
	if triangles != 6 or span.x > -0.28 or span.y < 0.27:
		return _fail("The compact needs a six-triangle wiper reaching across the lower rear window.")
	print("GSA_OTA_COMPACT_REAR_WIPER_PASS")
	return true


func _verify_compact_center_posts(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var points := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	for side: float in [-1.0, 1.0]:
		for y: float in [0.32628, 0.69679]:
			var front := Vector2(INF, -INF)
			var rear := Vector2(INF, -INF)
			for i in points.size():
				if normals[i].x * side < 0.95 or absf(points[i].y - y) > 0.001 or uv[i].y >= 0.25:
					continue
				var pane := floori(uv[i].x * 4.0)
				if pane == Glass.Pane.SIDE_FRONT:
					front = Vector2(minf(front.x, points[i].z), maxf(front.y, points[i].z))
				elif pane == Glass.Pane.SIDE_REAR:
					rear = Vector2(minf(rear.x, points[i].z), maxf(rear.y, points[i].z))
			var width := rear.x - front.y
			if not is_finite(width) or width < 0.081 or width > 0.131:
				return _fail("The compact needs a real 81–131 mm center post between its two side panes.")
			if front.x > -0.38 or rear.y < 1.2 or not front.x < front.y or not rear.x < rear.y:
				return _fail("The compact's center post must not shorten either original outside window end.")
	return true


func _verify_compact_rub_strip(body: MeshInstance3D) -> bool:
	# Three connected bands per flank preserve the original taper and add an 8 mm crown.
	# The front/rear endpoints remain on the same pressed side wall.
	var vertices := body.mesh.get_faces()
	for side: float in [-1.0, 1.0]:
		var front := Vector2(INF, -INF)
		var rear := front
		var count := 0
		var front_x := Vector2(INF,-INF)
		var rear_x := front_x
		for i in range(0, vertices.size(), 3):
			var on_strip := true
			for j in 3:
				var p := vertices[i + j]
				if (p.x * side < 0.856 or p.x * side > 0.871 or p.y < 0.062 or p.y > 0.145 or
						not (is_equal_approx(p.z, -0.81) or is_equal_approx(p.z, 0.83))):
					on_strip = false
					break
			if not on_strip:
				continue
			count += 1
			for j in 3:
				var p := vertices[i + j]
				if p.z < 0:
					front = Vector2(minf(front.x, p.y), maxf(front.y, p.y))
					front_x = Vector2(minf(front_x.x,p.x*side),maxf(front_x.y,p.x*side))
				else:
					rear = Vector2(minf(rear.x, p.y), maxf(rear.y, p.y))
					rear_x = Vector2(minf(rear_x.x,p.x*side),maxf(rear_x.y,p.x*side))
		if count != 6 or front.y - front.x < 0.070 or rear.y - rear.x < 0.040 or rear.y - rear.x > 0.047 \
				or absf(front_x.y-front_x.x-.008)>.00001 or absf(rear_x.y-rear_x.x-.008)>.00001:
			return _fail("The compact's molded flank bands must preserve both tapers and the 8 mm crown")
	return true


func _verify_compact_sill(body: MeshInstance3D) -> bool:
	var faces := body.mesh.get_faces()
	var triangles := 0
	var bottom_y := INF
	var positive_side := false
	var negative_side := false
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		if maxf(absf(a.z), maxf(absf(b.z), absf(c.z))) > 0.812 or minf(a.y, minf(b.y, c.y)) >= -0.30:
			continue
		if (c - a).cross(b - a).length_squared() <= 0.00000001:
			return _fail("The sill should be folded without degenerate triangles")
		triangles += 1
		for point in [a, b, c]:
			bottom_y = minf(bottom_y, point.y)
			if point.y < -0.40:
				positive_side = positive_side or point.x > 0.70
				negative_side = negative_side or point.x < -0.70
	if triangles != 14 or not positive_side or not negative_side or not is_equal_approx(bottom_y, -0.410):
		return _fail("Compact sill needs 135 mm of folded body between both unchanged wheel openings")
	print("Compact sill: 14 triangles, folded 135 mm below the old high door edge.")
	print("GSA_OTA_COMPACT_SILL_PASS")
	return true


func _verify_sedan_rear_bumper(body: MeshInstance3D) -> bool:
	var mesh := body.mesh.surface_get_arrays(0)
	var position := mesh[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var uv := mesh[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var colors := mesh[Mesh.ARRAY_COLOR] as PackedColorArray
	var index := mesh[Mesh.ARRAY_INDEX] as PackedInt32Array
	var count := 0
	var returns := Vector2i.ZERO
	var folds := {}
	var surface := PackedInt32Array()
	var quarters: Array[PackedVector3Array] = []
	for n in range(0, index.size(), 3):
		var face := [index[n], index[n + 1], index[n + 2]]
		if not face.all(func(i: int) -> bool:
			var p := position[i]
			return p.y >= -0.158 and p.y <= -0.037 and p.z >= 1.825 and p.z <= 1.959 and \
				uv[i] == Glass.SOLID_UV and colors[i].a > 0.99):
			continue
		count += 1
		surface.append(n)
		for i: int in face:
			var p := position[i]
			if absf(p.y - (-0.157 + 0.119 * 0.67)) < 0.00001:
				if absf(absf(p.x) - (0.728 + 0.016 * 0.67)) > 0.00001 or p.z > 1.958 \
						or not colors[i].is_equal_approx(Color("#4e534a")):
					return _fail("The new pressed shoulder escaped its bumper or lost the muted fold.")
				folds[signf(p.x)] = true
			if p.z < 1.86 and absf(p.x) > 0.80:
				returns += Vector2i(1, 0) if p.x < 0.0 else Vector2i(0, 1)
				var points := PackedVector3Array([p])
				for other: int in face:
					if other != i:
						points.append(position[other])
				quarters.append(points)
	if count != 8 or returns != Vector2i(2, 2) or folds.size() != 2:
		return _fail("The notchback needs a full-width rear shoulder and split returns on both quarters.")
	# Ray-check the actual steel, not the collider. Between the tip and
	# 1.93 m the return overlaps the lower shell in side projection.
	for quarter in quarters:
		var tip := quarter[0]
		if quarter[1].z <= 1.93 or quarter[2].z <= 1.93:
			return _fail("The notchback bumper returns must reach the rear face.")
		var a := tip.lerp(quarter[1], inverse_lerp(tip.z, quarter[1].z, 1.93))
		var b := tip.lerp(quarter[2], inverse_lerp(tip.z, quarter[2].z, 1.93))
		for probe in [tip, a, b, tip.lerp(a, 0.5), tip.lerp(b, 0.5), a.lerp(b, 0.5)]:
			var side := signf(tip.x)
			var origin := Vector3(side * 2.0, probe.y, probe.z)
			var shell := -INF
			for n in range(0, index.size(), 3):
				if surface.has(n):
					continue
				var hit: Variant = Geometry3D.ray_intersects_triangle(origin, -side * Vector3.RIGHT,
					position[index[n]], position[index[n + 1]], position[index[n + 2]])
				if hit is Vector3:
					shell = maxf(shell, (hit as Vector3).x * side)
			if not is_finite(shell) or probe.x * side - shell < 0.006:
				return _fail("The notchback bumper return intersects or crowds the lower quarter steel.")
	print("GSA_OTA_SEDAN_REAR_BUMPER_PRESS_PASS")
	return true


func _verify_sedan_radiator_mouth(body: MeshInstance3D) -> bool:
	var data := body.mesh.surface_get_arrays(0)
	var positions := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var tones := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var refs := {}
	var corners: Dictionary = {}
	for i in indices.size():
		var sample := indices[i]
		var point := positions[sample]
		if not is_equal_approx(point.z, -1.938) or absf(point.x) >= 0.235:
			continue
		var upper := is_equal_approx(point.y, 0.095)
		var width := 0.233 if upper else 0.191
		var value := Color("#6d746d") if upper else Color("#222924")
		if (not upper and not is_equal_approx(point.y, 0.020)) or not is_equal_approx(absf(point.x), width) or 				normals[sample].z > -0.999 or not uv[sample].is_equal_approx(Glass.SOLID_UV) or 				not tones[sample].is_equal_approx(value):
			return _fail("Sedan grille must stay inside the unlit lens carrier.")
		refs[int(i / 3)] = true
		corners[Vector2i(int(point.x > 0.0), int(upper))] = true
	if refs.size() != 2 or corners.size() != 4:
		return _fail("Sedan radiator needs the original two triangles and a formed taper.")
	# The shader tags these two tapered triangles. Verify the same literal
	# predicate cannot classify the side of another stock fleet style.
	for style in [VehicleArt.Style.HATCHBACK, VehicleArt.Style.WAGON, VehicleArt.Style.DELIVERY]:
		var other := VehicleArt.new().make_car(style, Color("#7d8b83"))
		var mesh_arrays := other.mesh.surface_get_arrays(0)
		var other_positions: PackedVector3Array = mesh_arrays[Mesh.ARRAY_VERTEX]
		var other_normals: PackedVector3Array = mesh_arrays[Mesh.ARRAY_NORMAL]
		for i in other_positions.size():
			var v: Vector3 = other_positions[i]
			var tagged := absf(v.z + 1.938) < 0.0001 and other_normals[i].z < -0.9 and (
				(absf(absf(v.x) - 0.191) < 0.0001 and absf(v.y - 0.020) < 0.0001) or
				(absf(absf(v.x) - 0.233) < 0.0001 and absf(v.y - 0.095) < 0.0001))
			if tagged:
				other.free()
				return _fail("The sedan grille mask spilled into another body style")
		other.free()
	print("GSA_OTA_SEDAN_RADIATOR_PASS")
	print("GSA_OTA_SEDAN_GRILLE_SCOPE_PASS 2")
	return true


func _verify_sedan_front_bumper(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var lower_tint := Color("#1b2220")
	var upper_tint := Color("#414841")
	for side: float in [-1.0, 1.0]:
		var return_bounds := AABB()
		var hits := 0
		var lower_hits := 0
		var upper_hits := 0
		for i in vertices.size():
			var v := vertices[i]
			if v.x * side < 0.75 or v.z > -1.80 or normals[i].x * side < 0.65:
				continue
			# Keep the old wrapped-fender geometry witness, now with distinct
			# lower and upper rubber tones at its four authored corners.
			var lower := colors[i].is_equal_approx(lower_tint) and 				(is_equal_approx(v.y,-0.149) or is_equal_approx(v.y,-0.122))
			var upper := colors[i].is_equal_approx(upper_tint) and 				(is_equal_approx(v.y,-0.055) or is_equal_approx(v.y,-0.061))
			if not lower and not upper:
				continue
			lower_hits += int(lower)
			upper_hits += int(upper)
			return_bounds = AABB(v, Vector3.ZERO) if hits == 0 else return_bounds.expand(v)
			hits += 1
		if hits < 4 or lower_hits < 2 or upper_hits < 2 or return_bounds.size.z < 0.09 or return_bounds.size.x < 0.07:
			return _fail("The notchback bumper must turn back onto both front fenders")
	print("GSA_OTA_SEDAN_WRAPPED_BUMPER_PASS")
	return true


func _verify_sedan_tail_panel(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var positions := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var tags := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var shades := [PackedColorArray([Color("#484e48"), Color("#303733")]),
		PackedColorArray([Color("#515951"), Color("#797e71")])]
	var count := Vector2i.ZERO
	var bounds := AABB()
	var valid := false
	for i in range(0, indices.size(), 3):
		var found := 0
		var strip := -1
		for j in 3:
			var k := indices[i + j]
			var v := positions[k]
			if absf(v.z - 1.937) > 0.0002 or absf(v.x) > 0.366 or v.y < -0.027 or v.y > 0.134:
				continue
			var c := colors[k]
			var match_tone := -1
			for band in 2:
				for expected: Color in shades[band]:
					if Vector3(c.r,c.g,c.b).distance_to(Vector3(expected.r,expected.g,expected.b)) < 0.006:
						match_tone = band
			if match_tone < 0:
				continue
			var bottom := -0.026 if match_tone==0 else 0.111
			var expected: Color = shades[match_tone][0 if absf(v.y-bottom)<0.0002 else 1]
			if Vector3(c.r,c.g,c.b).distance_to(Vector3(expected.r,expected.g,expected.b)) >= 0.006:
				return _fail("Sedan tail panel shade is inverted or missing")
			if normals[k].z < 0.99 or c.a != 1.0 or tags[k] != Vector2(1, 0) or (strip >= 0 and strip != match_tone):
				return _fail("Sedan trunk garnish must be opaque and must not act as a rear lamp.")
			found += 1
			strip = match_tone
			bounds = bounds.expand(v) if valid else AABB(v, Vector3.ZERO)
			valid = true
		if found == 3:
			count[strip] += 1
		elif found != 0:
			return _fail("Sedan rear finish escaped its own panel.")
	if count != Vector2i(2, 2) or not bounds.size.is_equal_approx(Vector3(0.730, 0.159, 0.0)):
		return _fail("The notchback needs a shallow two-tone surround between the tail lamps.")
	print("Sedan rear: four opaque inset triangles between the lamps.")
	print("GSA_OTA_SEDAN_TAIL_PANEL_PASS")
	print("GSA_OTA_SEDAN_TAIL_TRIM_DEPTH_PASS 4")
	return true


func _verify_hatch_release(body: MeshInstance3D) -> bool:
	var faces := body.mesh.get_faces()
	var outside := 0
	var inside := 0
	for i in range(0, faces.size(), 3):
		var on_release := true
		for v in [faces[i], faces[i + 1], faces[i + 2]]:
			on_release = on_release and absf(v.x) <= 0.164 and v.y >= 0.134 and v.y <= 0.187
		if not on_release:
			continue
		if absf(faces[i].z - 1.831) < 0.0001:
			outside += 1
		if absf(faces[i].z - 1.833) < 0.0001:
			inside += 1
	if outside != 2 or inside != 2:
		return _fail("The compact release needs two panels above the plate, away from the glass and lights.")
	print("GSA_OTA_HATCH_RELEASE_PASS 4")
	return true


func _verify_hatch_liftgate(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var positions := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var tags := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var triangles := 0
	var bounds := AABB()
	for i in range(0, indices.size(), 3):
		var count := 0
		for j in 3:
			var k := indices[i + j]
			var v := positions[k]
			if absf(v.z - 1.827) > 0.0001 or absf(v.x) > 0.511 or v.y < 0.006 or v.y > 0.181:
				continue
			var expected := Color("#343b37") if v.y < 0.09 else Color("#555a50")
			var c := colors[k]
			if Vector3(c.r, c.g, c.b).distance_to(Vector3(expected.r, expected.g, expected.b)) > 0.006:
				continue
			if normals[k].z < 0.99 or c.a != 1.0 or tags[k] != Vector2(1, 0):
				return _fail("Compact liftgate trim must be opaque and separate from the brake lenses.")
			bounds = AABB(v, Vector3.ZERO) if triangles == 0 and count == 0 else bounds.expand(v)
			count += 1
		if count == 3:
			triangles += 1
		elif count != 0:
			return _fail("Compact liftgate trim escaped the central panel.")
	if triangles != HATCH_LIFTGATE_TRIANGLES or not bounds.size.is_equal_approx(Vector3(1.020, 0.173, 0.0)):
		return _fail("Compact liftgate needs two shallow faces between the tail lamps.")
	print("GSA_OTA_HATCH_LIFTGATE_PASS 2")
	return true


func _verify_hatch_rear_apron(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var positions := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var triangles := 0
	var inserts := 0
	var returns := Vector2i.ZERO
	for start in range(0, indices.size(), 3):
		var inside := true
		var reflector := true
		var tip := Vector3.ZERO
		for j in 3:
			var v := positions[indices[start + j]]
			if absf(v.x) > 0.757 or v.y < -0.158 or v.y > -0.037 or v.z < 1.721 or v.z > 1.849:
				inside = false
				break
			reflector = reflector and absf(v.x) >= 0.40 and absf(v.x) <= 0.54 \
				and v.y >= -0.127 and v.y <= -0.081 and v.z >= 1.838 and v.z <= 1.845
			if v.z < 1.740:
				tip = v
		if inside and reflector:
			inserts += 1
		elif inside:
			triangles += 1
			if tip.x < -0.73:
				returns.x += 1
			elif tip.x > 0.73:
				returns.y += 1
	if triangles != 4 or inserts != HATCH_REFLECTOR_TRIANGLES or returns != Vector2i.ONE or indices.size() != SHELL_TRIANGLES[0] * 3:
		return _fail("Compact rear apron must retain its two corners within the exact hatch shell budget.")
	print("GSA_OTA_HATCH_REAR_APRON_PASS")
	return true


func _verify_hatch_crown(body: MeshInstance3D) -> bool:
	var data := body.mesh.surface_get_arrays(0)
	var vertices := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var tags := data[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var triangles := 0
	var seams := 0
	var apex := -INF
	for i in range(0, indices.size(), 3):
		var roof_vertices := 0
		for j in 3:
			var v := vertices[indices[i + j]]
			if v.y >= 0.7389:
				roof_vertices += 1
		if roof_vertices != 3:
			continue
		triangles += 1
		for j in 3:
			var k := indices[i + j]
			var v := vertices[k]
			var edge := is_equal_approx(absf(v.x), 0.630) or is_equal_approx(v.z, -0.66) or is_equal_approx(v.z, 1.34)
			if normals[k].y < 0.97 or tags[k] != Vector2(2, 0) or colors[k].a != 1.0:
				return _fail("The crown needs a shallow opaque painted shell without wheel animation tags.")
			if absf(v.x) > 0.631 or v.z < -0.661 or v.z > 1.341:
				return _fail("The crown moved an edge of the compact greenhouse.")
			if edge and not is_equal_approx(v.y, 0.739):
				return _fail("The crown broke a fixed roof-to-glass seam.")
			seams += int(edge)
			apex = maxf(apex, v.y)
	if triangles != 24 or seams == 0 or not is_equal_approx(apex, 0.822):
		return _fail("The hatchback needs a 24-triangle crown with 83 mm of clearance above its original roof.")
	print("Hatch crown: 83 mm rise above fixed glass seams, one opaque surface.")
	print("GSA_OTA_HATCH_CROWN_PASS")
	return true


func _verify_hatch_bumper(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var positions := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var tags := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var tones := PackedColorArray([Color("#787269"), Color("#444841"), Color("#323633").darkened(0.17)])
	var strip_counts := Vector3i.ZERO
	var tips := Vector2.ZERO
	var front := INF
	for i in range(0, indices.size(), 3):
		var corner_count := 0
		var strip := -1
		for j in 3:
			var k := indices[i + j]
			var v := positions[k]
			if v.y < -0.159 or v.y > -0.043 or v.z < -1.889 or v.z > -1.740:
				continue
			var selected := -1
			for t in tones.size():
				if Vector3(colors[k].r, colors[k].g, colors[k].b).distance_to(Vector3(tones[t].r, tones[t].g, tones[t].b)) < 0.006:
					selected = t
			if selected < 0:
				continue
			if normals[k].z >= 0.0 or tags[k] != Vector2(1, 0) or not uv[k].is_equal_approx(Glass.SOLID_UV):
				return _fail("The compact bumper lost its forward normals or entered a wheel or glass pass.")
			if strip >= 0 and strip != selected:
				return _fail("The bumper bevel and center band need separate faces.")
			strip = selected
			corner_count += 1
			front = minf(front, v.z)
			if v.z > -1.774:
				tips[int(v.x > 0.0)] = maxf(tips[int(v.x > 0.0)], absf(v.x))
		if corner_count == 3:
			strip_counts[strip] += 1
		elif corner_count != 0:
			return _fail("The compact bumper treatment spilled beyond its own shell.")
	if strip_counts != Vector3i(10, 10, 10) or not tips.is_equal_approx(Vector2(0.812, 0.812)) or not is_equal_approx(front, -1.888):
		return _fail("The hatch needs three connected bumper runs, two corner returns and the same nose depth.")
	print("Compact bumper: 30 triangles on the opaque batch, wrapped to both fenders.")
	print("GSA_OTA_HATCH_MOLDED_BUMPER_PASS")
	return true


func _verify_hatch_front(body: MeshInstance3D) -> bool:
	var data := body.mesh.surface_get_arrays(0)
	var verts := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var intake := AABB()
	var points := 0
	var lamps: Array[Dictionary] = [{}, {}]
	var lower_reflectors: Array[Dictionary] = [{}, {}]
	var corners: Array[Dictionary] = [{}, {}]
	for i in verts.size():
		var v := verts[i]
		if v.z > -1.866 or normals[i].z > -0.99 or v.y < -0.024 or v.y > 0.103:
			continue
		if colors[i].is_equal_approx(Color("#292e29")):
			intake = AABB(v, Vector3.ZERO) if points == 0 else intake.expand(v)
			points += 1
		var side := 0 if v.x < 0.0 else 1
		if (is_equal_approx(absf(v.x), 0.405) or is_equal_approx(absf(v.x), 0.644)) \
				and is_equal_approx(v.z, -1.872):
			if normals[i] != Vector3.FORWARD:
				return _fail("Compact optical relief must not move or tilt either lens.")
			if is_equal_approx(v.y, 0.102) and colors[i].is_equal_approx(Color("#e5dbc0")):
				lamps[side][v] = true
			elif is_equal_approx(v.y, 0.027) and colors[i].is_equal_approx(Color("#8f9992")):
				lower_reflectors[side][v] = true
			else:
				return _fail("Compact lenses need pale glass above the shaded reflector.")
		if absf(v.x) >= 0.64 and absf(v.x) <= 0.71 and colors[i].is_equal_approx(Color("#b47640")):
			corners[side][v] = true
	if points != 4 or not is_equal_approx(intake.size.x, 0.796) or not is_equal_approx(intake.size.y, 0.056) or \
			intake.end.y > 0.034 or lamps[0].size() != 2 or lamps[1].size() != 2 or \
			lower_reflectors[0].size() != 2 or lower_reflectors[1].size() != 2 or \
			corners[0].size() != 4 or corners[1].size() != 4:
		return _fail("Hatch nose needs a separate low intake, twin headlamps and outboard indicators.")
	var lip_low: Dictionary = {}
	var lip_high: Dictionary = {}
	for i in verts.size():
		var v := verts[i]
		if normals[i].z > -0.97 or normals[i].y < 0.18 or normals[i].y > 0.21:
			continue
		if is_equal_approx(absf(v.x), 0.402) and is_equal_approx(v.y, 0.034) and is_equal_approx(v.z, -1.880):
			lip_low[v] = colors[i].get_luminance()
		if is_equal_approx(absf(v.x), 0.492) and is_equal_approx(v.y, 0.105) and is_equal_approx(v.z, -1.866):
			lip_high[v] = colors[i].get_luminance()
	if lip_low.size() != 2 or lip_high.size() != 2 or lip_high.values().min() - lip_low.values().max() < 0.10:
		return _fail("The compact needs a shaded pressed lip above the unchanged air slot.")
	print("GSA_OTA_HATCH_STAMPED_INTAKE_PASS")
	var wraps := Vector2i.ZERO
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	for i in range(0, indices.size(), 3):
		var side := signf(verts[indices[i]].x)
		var wrap := true
		var finish_colors := 0
		for j in 3:
			var k := indices[i + j]
			var v := verts[k]
			var x := absf(v.x)
			var inner := is_equal_approx(x, 0.700) and is_equal_approx(v.z, -1.875)
			var outer := is_equal_approx(x, 0.815) and is_equal_approx(v.z, -1.713)
			if signf(v.x) != side or not (inner or outer) or v.y < 0.016 or v.y > 0.100:
				wrap = false
				break
			if uv[k] == Glass.SOLID_UV and normals[k].x * side > 0.78 and normals[k].z < -0.55 					and colors[k].a == 1.0 and colors[k].r > colors[k].g and colors[k].g > colors[k].b:
				finish_colors += 1
		if wrap:
			if finish_colors != 3:
				return _fail("The hatch indicator returns need opaque amber paint and outward normals.")
			wraps += Vector2i(1, 0) if side < 0.0 else Vector2i(0, 1)
	if wraps != Vector2i(2, 2) or indices.size() / 3 != SHELL_TRIANGLES[0]:
		return _fail("The hatch needs exactly two wrap triangles per roadside corner on the original batch.")
	print("Hatch nose: low %.3f x %.3f m intake; two outboard amber corners with four wrap triangles." % [intake.size.x, intake.size.y])
	print("GSA_OTA_HATCH_LENS_RELIEF_PASS 4")
	print("GSA_OTA_HATCH_FRONT_PASS")
	return true


func _verify_rocker_weathering(body: MeshInstance3D, hatch: bool) -> bool:
	var data := body.mesh.surface_get_arrays(0)
	var vertices := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var uv := data[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var ranges := Vector2.ZERO
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var tile := 0 if hatch else 1
		if Glass.door_tile(uv[a]) != tile or Glass.door_tile(uv[b]) != tile or Glass.door_tile(uv[c]) != tile:
			continue
		var lo := minf(vertices[a].y, minf(vertices[b].y, vertices[c].y))
		var hi := maxf(vertices[a].y, maxf(vertices[b].y, vertices[c].y))
		if lo >= -0.22 or not is_equal_approx(hi, 0.11):
			continue
		var spread := 0.0
		for channel in 3:
			var lo_color := minf(colors[a][channel], minf(colors[b][channel], colors[c][channel]))
			var hi_color := maxf(colors[a][channel], maxf(colors[b][channel], colors[c][channel]))
			spread = maxf(spread, (hi_color - lo_color) * 255.0)
		if vertices[a].x > 0.0:
			ranges.x = maxf(ranges.x, spread)
		else:
			ranges.y = maxf(ranges.y, spread)
	if minf(ranges.x, ranges.y) < (2.0 if hatch else 5.0) or maxf(ranges.x, ranges.y) > 26.0 or \
			absf(ranges.x - ranges.y) > 0.05:
		return _fail("Muted sill tone should fade toward the belt on both flanks: %s" % [ranges])
	print("Rocker dust %s: %.1f / %.1f RGB8 channel steps on original door faces." %
		["hatchback" if hatch else "sedan", ranges.x, ranges.y])
	print("GSA_OTA_ROCKER_DUST_PASS")
	return true


func _verify_door_mirrors(body: MeshInstance3D, hatch: bool) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var mount_z := -0.889 if hatch else -0.866
	var inner := 0.807 if hatch else 0.824
	for side: float in [-1.0, 1.0]:
		# Keep all four original rear corners for both styles, rather than
		# treating the intentionally inset glass as the exterior shell.
		var expected := PackedVector3Array([Vector3(inner * side, 0.299, mount_z + 0.033),
			Vector3(0.950 * side, 0.317, mount_z + 0.017),
			Vector3(0.950 * side, 0.388, mount_z + 0.017),
			Vector3(inner * side, 0.405, mount_z + 0.033)])
		var lens := PackedVector3Array()
		for uv in [Vector2(0.16, 0.17), Vector2(0.84, 0.17), Vector2(0.84, 0.83), Vector2(0.16, 0.83)]:
			lens.append(expected[0].lerp(expected[1], uv.x).lerp(expected[3].lerp(expected[2], uv.x), uv.y)
				+ Vector3.FORWARD * 0.003)
		var rim_corners := {}
		var lens_corners := {}
		var lens_indices := {}
		for index in vertices.size():
			var point := vertices[index]
			if point.x * side < inner - 0.001 or point.x * side > 0.951 or absf(point.z - mount_z) >= 0.04:
				continue
			if colors[index].is_equal_approx(Color("#363d38")):
				for corner in expected.size():
					if expected[corner].is_equal_approx(point):
						rim_corners[corner] = true
			for corner in lens.size():
				var color := Color("#556663") if corner < 2 else Color("#a6b0a2")
				if lens[corner].is_equal_approx(point) and colors[index].is_equal_approx(color) and \
						normals[index].dot(Vector3.BACK) >= 0.98:
					lens_corners[corner] = true
					lens_indices[index] = corner
		if rim_corners.size() != 4:
			return _fail("The traffic mirror bezel moved from the four original rear corners")
		if lens_corners.size() != 4:
			return _fail("The traffic mirror lost a rear-facing inset lens corner: %d/4" % lens_corners.size())
		var glass_faces := 0
		for i in range(0, indices.size(), 3):
			if lens_indices.has(indices[i]) and lens_indices.has(indices[i + 1]) and lens_indices.has(indices[i + 2]):
				glass_faces += 1
		if glass_faces != 2:
			return _fail("The traffic mirror lost its two rear-facing glass triangles: %d" % glass_faces)
	print("GSA_OTA_TRAFFIC_MIRRORS_PASS")
	return true


# The compact lower red lens now has four exactly authored optical
# shades; still require the original brake alpha and rear return envelope.
func _rear_lens_color_matches(tone: Color, lens: Color, hatch: bool) -> bool:
	if hatch and lens.a == 0.0:
		return tone.a == 0.0 and tone.to_html(true) in ["a3463600", "b9726600", "85392c00", "8c564d00"]
	return tone.is_equal_approx(lens)


func _verify_taillight_returns(body: MeshInstance3D, hatch: bool) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var rear := 1.826 if hatch else 1.936
	for side: float in [-1.0, 1.0]:
		for lens: Color in [Color("#a3463600"), Color("#c7834e")]:
			var return_edge := INF
			var rear_edge := -INF
			var outer := 0.0
			for index in vertices.size():
				var point := vertices[index]
				if point.x * side > 0.0 and point.z > rear - 0.20 and _rear_lens_color_matches(colors[index], lens, hatch):
					return_edge = minf(return_edge, point.z)
					rear_edge = maxf(rear_edge, point.z)
					outer = maxf(outer, point.x * side)
			if rear_edge < rear or rear_edge - return_edge < (0.118 if hatch else 0.058) or outer < 0.788:
				return _fail("The rear lens does not wrap onto both rear quarters")
	for index in vertices.size():
		var tone := colors[index]
		if tone.a < 0.99 and (tone.a > 0.01 or not _rear_lens_color_matches(tone, Color("#a3463600"), hatch) or vertices[index].z < rear - 0.20):
			return _fail("Only the rear red lenses can brighten under braking")
	print("GSA_OTA_TRAFFIC_TAIL_CLUSTERS_PASS")
	return true


func _verify_pressed_shoulders(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	for side: float in [-1.0, 1.0]:
		var pressed := 0
		for index in vertices.size():
			var v := vertices[index]
			var facing := normals[index]
			if v.x * side > 0.75 and v.y >= 0.23 and v.y <= 0.30 and absf(v.z) <= 0.94 and \
					facing.x * side >= 0.82 and facing.y >= 0.16 and facing.y <= 0.52:
				pressed += 1
		if pressed < 3:
			return _fail("The traffic body needs a continuous pressed shoulder on both sides")
	print("GSA_OTA_TRAFFIC_SHOULDERS_PASS")
	return true


func _verify_paint_finish(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var marks := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var colors := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var painted := 0
	for i in range(0, indices.size(), 3):
		var marked := 0
		for corner in 3:
			var at := indices[i + corner]
			if marks[at].x <= 1.5:
				continue
			var tex := uv[at]
			if marks[at].y != 0.0 or colors[at].a < 0.999 or not (tex.is_equal_approx(Glass.SOLID_UV) or \
					Glass.is_hood_texcoord(tex) or Glass.door_tile(tex) >= 0):
				return _fail("Paint sheen leaked onto a window, a rotating wheel, or a brake lens")
			marked += 1
		if marked != 0 and marked != 3:
			return _fail("Paint sheen crossed a material boundary inside a triangle")
		painted += int(marked == 3)
	if painted < 100 or painted > 320:
		return _fail("Period paint finish lost its separate sheet-metal triangles")
	print("Traffic paint finish: %d sheet-metal triangles on the original opaque batch." % painted)
	print("GSA_OTA_TRAFFIC_PAINT_FINISH_PASS")
	return true


func _verify_sedan_hood(body: MeshInstance3D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var positions := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var faces := 0
	for i in range(0, indices.size(), 3):
		var marked := 0
		for corner in 3:
			var at := indices[i + corner]
			var tex := uv[at]
			if not Glass.is_hood_texcoord(tex):
				continue
			if tex.x <= 0.48 or normals[at].y < 0.84 or positions[at].z < -1.931 or positions[at].z > -0.879:
				return _fail("The hood finish leaked onto a wheel or a non-hood panel: %s / %s / %s" % [tex, positions[at], normals[at]])
			marked += 1
		if marked != 0 and marked != 3:
			return _fail("A triangle crossed the hood atlas boundary")
		faces += int(marked == 3)
	var top := Glass.atlas().get_image()
	if faces < 20 or top.get_pixel(66, 92).get_luminance() > 0.78 or \
			top.get_pixel(66, 77).get_luminance() < 0.97:
		return _fail("Sedan bonnet needs a pressed line without an additional draw surface")
	print("Sedan hood press: %d triangles on the stock opaque surface." % faces)
	print("GSA_OTA_SEDAN_HOOD_PRESS_PASS")
	return true


func _verify_neutral_atlas(atlas: Image) -> bool:
	var uv := Glass.SOLID_UV
	if uv.x < 0.48 or uv.y < 0.5 or Glass.door_tile(uv) >= 0:
		return _fail("Solid vehicle paint must not sample wheels, glass or door ink")
	# Four bilinear texels at each of the first three mip levels correspond
	# to this eight-by-eight base footprint. Check all of it, not one pixel.
	var pixel := Vector2i(uv * Vector2(atlas.get_size()))
	for y in range(pixel.y - 4, pixel.y + 4):
		for x in range(pixel.x - 4, pixel.x + 4):
			if not atlas.get_pixel(x, y).is_equal_approx(Color.WHITE):
				return _fail("Neutral vehicle paint was polluted at atlas texel %d,%d" % [x, y])
	if Glass.is_hood_texcoord(uv):
		return _fail("Solid vehicle paint must not sample hood ink")
	print("GSA_OTA_NEUTRAL_TRAFFIC_ATLAS_PASS")
	return true


func _verify_front_cabin_layers() -> bool:
	var hatch := VehicleArt.new().make_car(VehicleArt.Style.HATCHBACK, Color("#815c50"))
	var wagon := VehicleArt.new().make_car(VehicleArt.Style.WAGON, Color("#826f58"))
	var finish := hatch.material_override as ShaderMaterial
	var layered := Glass.front_cabin()
	var isolated: bool = finish != null and finish == wagon.material_override and finish.next_pass == null and \
		finish.get_shader_parameter("front_cabin") == layered and finish.get_shader_parameter("albedo_atlas") == Glass.atlas() and \
		hatch.get_instance_shader_parameter(&"traffic_front_cabin") != true and \
		wagon.get_instance_shader_parameter(&"traffic_front_cabin") != true
	hatch.free()
	wagon.free()
	if not isolated:
		return _fail("The shared factory must leave the dedicated front cabin off by default")
	var cabin := layered.get_image()
	if cabin.get_size() != Vector2i(32, 32) or not cabin.has_mipmaps() or cabin.get_mipmap_count() != 5:
		return _fail("Cabin color needs its own complete small mip chain")
	var old_atlas := Glass.atlas().get_image()
	# Compare the original dashboard above its lip without the new mirror.
	var original_cabin: Image = Glass._atlas_painter().front_cabin_image(false)
	for y in 19:
		for x in 32:
			if original_cabin.get_pixel(x, y) != old_atlas.get_pixel(x, y):
				return _fail("The dash must not change the existing sky or the cabin above it")
	# The partial rim is darker than the view through it. The low dash
	# has a raised driver binnacle, a lower passenger shelf and a dark face.
	var wheel := cabin.get_pixel(11, 22).get_luminance() - cabin.get_pixel(11, 20).get_luminance()
	var shelf := cabin.get_pixel(25, 27).get_luminance() - cabin.get_pixel(25, 30).get_luminance()
	var binnacle := cabin.get_pixel(11, 25).get_luminance() - cabin.get_pixel(25, 25).get_luminance()
	if wheel < 0.075 or shelf < 0.13 or binnacle < 0.15:
		return _fail("The front cabin needs a restrained wheel and a layered asymmetric dashboard")
	print("Traffic front cabin: wheel %.3f, dash face %.3f, instrument rise %.3f." % [wheel, shelf, binnacle])
	print("GSA_OTA_TRAFFIC_FRONT_CABIN_DEPTH_PASS")
	return true


func _verify_live_front_cabins() -> bool:
	var paths := ["TrafficWest/TrafficHatchback", "TrafficEast/TrafficSedan", "TrafficDockVan/TrafficDelivery"]
	var shared: ShaderMaterial
	for path in paths:
		var body := current_scene.get_node_or_null(path) as MeshInstance3D
		if body == null or body.get_instance_shader_parameter(&"traffic_front_cabin") != true:
			return _fail("The live route car did not opt into the front cabin: " + path)
		if body.get_instance_shader_parameter(&"parked_estate_rear") == true:
			return _fail("The cargo shelf must not shade moving traffic glass: " + path)
		var finish := body.material_override as ShaderMaterial
		if finish == null or finish.get_shader_parameter(&"albedo_atlas") != Glass.atlas() or \
				finish.get_shader_parameter(&"front_cabin") != Glass.front_cabin() or \
				(shared != null and finish != shared):
			return _fail("Moving traffic must keep its shared side and dashboard glass")
		if not _verify_sedan_bonnet_finish_scope(body, path == "TrafficEast/TrafficSedan"):
			return false
		shared = finish
	var parked := current_scene.get_node_or_null("DepotParkedWagon/StationWagon") as MeshInstance3D
	if parked == null or parked.get_instance_shader_parameter(&"traffic_front_cabin") == true:
		return _fail("The parked wagon must not opt into the moving dashboard")
	if parked.get_instance_shader_parameter(&"parked_estate_rear") != true:
		return _fail("The parked wagon rear glass lacks its cargo shelf")
	if not _verify_sedan_bonnet_finish_scope(parked, false) or not _verify_empty_parked_wagon(parked, shared.shader) \
			or not _verify_estate_roof_rail_gap(parked) or not _verify_estate_quarter_scope(parked):
		return false
	for side: float in [-1.0, 1.0]:
		var tip := Vector3(side * 0.775, -0.085, 1.808)
		var corner_found := false
		for point in parked.mesh.get_faces():
			if point.is_equal_approx(tip):
				corner_found = true
				break
		if not corner_found:
			return _fail("Parked wagon rear bumper must turn back into both original corners")
	var pickup := current_scene.get_node_or_null("DepotServicePickup/ServicePickupBody") as MeshInstance3D
	var pickup_finish := pickup.material_override as StandardMaterial3D if pickup != null else null
	if pickup_finish == null or pickup_finish.albedo_texture != ServicePickup._vacant_pickup_glass():
		return _fail("The parked service pickup must use a vacant windshield.")
	if not _verify_pickup_windscreen(pickup, pickup_finish.albedo_texture):
		return false
	var van := current_scene.get_node_or_null("DepotPanelVan/PanelVanBody") as MeshInstance3D
	var wagon_atlas := (parked.material_override as ShaderMaterial).get_shader_parameter(&"albedo_atlas") as Texture2D
	if not _verify_empty_parked_panel_van(van, wagon_atlas):
		return false
	print("GSA_OTA_PARKED_ESTATE_CARGO_SHELF_PASS")
	print("GSA_OTA_TRAFFIC_FRONT_CABIN_ROUTE_ONLY_PASS")
	return true


func _verify_pickup_windscreen(body: MeshInstance3D, texture: Texture2D) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var windshield_corners := 0
	var rim_corners := 0
	for index in indices:
		var texel := uv[index]
		if texel.x >= 4.0 / 128.0 and texel.x <= 60.0 / 128.0 \
				and texel.y >= 68.0 / 128.0 and texel.y <= 124.0 / 128.0:
			var wheel_point := vertices[index]
			if absf(wheel_point.x) < 0.939 or absf(wheel_point.x) > 0.951 \
					or Vector2(wheel_point.y + 0.33, absf(wheel_point.z) - 1.2).length() > 0.175:
				return _fail("Only the four existing wheel faces may use the pickup rim tile.")
			rim_corners += 1
		if texel.x >= 0.25 or texel.y >= 0.25:
			continue
		var point := vertices[index]
		if point.z <= -0.87 or point.z >= -0.465 or point.y <= 0.27:
			return _fail("Only the pickup windscreen may address the new front cell.")
		windshield_corners += 1
	if windshield_corners != 6 or rim_corners != 144:
		return _fail("The pickup must keep two original windscreen triangles and four 12-triangle rim fans.")
	var old := Glass.without_sedan_grips(Glass.atlas().get_image())
	var trial := texture.get_image()
	if old.get_size() != trial.get_size() or old.get_format() != trial.get_format() 			or old.get_mipmap_count() != trial.get_mipmap_count():
		return _fail("The pickup atlas must keep its original mip layout.")
	var src := old.get_data()
	var dst := trial.get_data()
	var altered := 0
	for mip in old.get_mipmap_count() + 1:
		var width := old.get_width() >> mip
		var front := Glass.CELL_SIZE >> mip
		var offset := old.get_mipmap_offset(mip)
		for i in width * width * 3:
			if src[offset + i] == dst[offset + i]:
				continue
			var texel := i / 3
			var x := texel % width
			var y := texel / width
			var step := float(1 << mip)
			var in_windscreen := mip < 4 and x < front - 1 and y < front
			var in_rim := mip < 4 and x >= ceili(4.0 / step) and x < (60 >> mip) \
				and y >= ceili(68.0 / step) and y < (124 >> mip)
			var in_rear_slider := mip < 4 and x >= ceili(36.0 / step) and x < (60 >> mip) and y < front
			if not in_windscreen and not in_rim and not in_rear_slider:
				return _fail("The pickup atlas must leave all pixels outside the three scoped tiles and coarse mips exact.")
			if in_windscreen:
				altered += 1
	if altered <= 900:
		return _fail("The new pickup dashboard must read through its front cell.")
	print("GSA_OTA_PICKUP_VACANT_WINDSCREEN_PASS")
	return true


func _verify_sedan_bonnet_finish_scope(body: MeshInstance3D, is_notchback: bool) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var roles := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	var occupied := 0
	for i in range(0, indices.size(), 3):
		var bonnet := 0
		var satin := 0
		for j in 3:
			var corner := indices[i + j]
			# Read the actual finish channel consumed by the shared material.
			satin += int(roles[corner].x == VehicleArt.SEDAN_BONNET_TAG.x)
			# Independent panel ownership: the dedicated bonnet atlas tile.
			# Its upper/front geometry is checked separately by _verify_sedan_hood.
			bonnet += int(is_notchback and Glass.is_hood_texcoord(uv[corner]))
		if (satin != 0 and satin != 3) or (bonnet != 0 and bonnet != 3) or satin != bonnet:
			return _fail("Sedan bonnet satin finish escaped or missed its atlas panel on %s (triangle %d)" %
				[body.name, i / 3])
		occupied += int(bonnet == 3)
	if is_notchback and occupied == 0:
		return _fail("The live notchback has no bonnet finish panel")
	return true


func _verify_empty_parked_panel_van(van: MeshInstance3D, empty_atlas: Texture2D) -> bool:
	var skin := van.material_override as StandardMaterial3D if van != null else null
	if skin == null or skin.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or skin.next_pass != null or \
			van.mesh.get_surface_count() != 1 or van.mesh.get_faces().size() != 958 * 3:
		return _fail("Parked panel van must keep one opaque surface and the 958-triangle body")
	if empty_atlas != Glass.empty_cabin_atlas() or skin.albedo_texture != Glass.parked_panelvan_atlas() or \
			skin.albedo_texture == empty_atlas or skin.albedo_texture == Glass.atlas():
		return _fail("The parked panel van must keep its isolated empty-cabin finish")
	print("Parked panel van: shares the wagon's empty seats, still one opaque surface and 958 triangles.")
	print("GSA_OTA_PARKED_PANEL_VAN_EMPTY_GLASS_PASS")
	return true


func _verify_estate_roof_rail_gap(wagon: MeshInstance3D) -> bool:
	var faces := wagon.mesh.get_faces()
	for side: float in [-1.0, 1.0]:
		for station: Vector2 in [Vector2(-0.16, 1), Vector2(0.55, 0), Vector2(1.29, 1)]:
			# The original crown height stays fixed and both support feet
			# intersect this witness; the long center span clears it.
			var from := Vector3(side * 0.49, 0.745, station.x)
			var to := Vector3(side * 0.36, 0.745, station.x)
			var hits := false
			for i in range(0, faces.size(), 3):
				if Geometry3D.segment_intersects_triangle(from, to, faces[i], faces[i+1], faces[i+2]) != null:
					hits = true
					break
			if hits != (station.y > 0.5):
				return _fail("The wagon roof rail needs fixed feet and a clear center span.")
	if wagon.mesh.get_aabb().end.y > 0.763 or wagon.mesh.get_aabb().end.y < 0.761:
		return _fail("Roof rails changed the wagon's original upper envelope.")
	print("GSA_OTA_ESTATE_ROOF_RAIL_GAP_PASS")
	return true


func _verify_estate_quarter_scope(wagon: MeshInstance3D) -> bool:
	var arrays := wagon.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var length := order.size() if not order.is_empty() else points.size()
	var sides := Vector2i.ZERO
	for triangle in range(0, length, 3):
		var hits := 0
		var side := 0.0
		for corner in range(triangle, triangle + 3):
			var i: int = order[corner] if not order.is_empty() else corner
			if absf(normals[i].x) > 0.7 and points[i].z > 0.99 and uv[i].x > 0.75 and uv[i].y < 0.25:
				hits += 1
				side += signf(points[i].x)
		if hits == 0:
			continue
		if hits != 3 or absf(side) != 3:
			return _fail("Estate cargo glass mask crosses an original window triangle")
		if side < 0:
			sides.x += 1
		else:
			sides.y += 1
	if sides != Vector2i(2, 2):
		return _fail("Estate cargo shelf must apply to the two fixed side panes only")
	print("GSA_OTA_ESTATE_QUARTER_PANE_SCOPE_PASS 4")
	return true


func _verify_empty_parked_wagon(parked: MeshInstance3D, traffic_shader: Shader) -> bool:
	var finish := parked.material_override as ShaderMaterial
	if finish == null or finish.shader != traffic_shader or finish.next_pass != null or \
			parked.mesh.get_surface_count() != 1 or parked.mesh.get_faces().size() != (844 + 28 + 4 + 8 + 64 + 4 + 16 + 28 + 24 + 8 + 24) * 3:
		return _fail("Vacant parked wagon must use one opaque surface including rear/front wipers, four plate triangles and sixteen additional mirror-cap triangles and 28 additional fluted glass triangles and 24 additional radiator rib triangles and eight additional side strip triangles and 24 molded grip triangles")
	var parked_texture := finish.get_shader_parameter(&"albedo_atlas") as ImageTexture
	if parked_texture == null or parked_texture == Glass.atlas():
		return _fail("The parked wagon still uses the shared driver silhouette")
	var empty := parked_texture.get_image()
	# The moving sedan has its own sill; preserve the original parked door.
	var original := Glass._legacy_moving_image()
	if empty.get_size() != original.get_size() or not empty.has_mipmaps() or \
			empty.get_mipmap_count() != original.get_mipmap_count():
		return _fail("The parked finish must keep the existing atlas layout and mip chain")
	for y in empty.get_height():
		for x in empty.get_width():
			var front_panes := y < 64 and (x < 32 or (x >= 64 and x < 96))
			if not front_panes and empty.get_pixel(x, y) != original.get_pixel(x, y):
				return _fail("Vacancy paint leaked out of the front glass cells and their padding")
	var front_head := empty.get_pixel(11, 17).get_luminance() - original.get_pixel(11, 17).get_luminance()
	var side_head := empty.get_pixel(84, 17).get_luminance() - original.get_pixel(84, 17).get_luminance()
	var left_seat := empty.get_pixel(11, 26).get_luminance()
	var right_seat := empty.get_pixel(23, 26).get_luminance()
	if front_head < 0.07 or side_head < 0.05 or absf(left_seat - right_seat) > 0.01 or \
			left_seat > empty.get_pixel(16, 26).get_luminance() - 0.03 or \
			empty.get_pixel(85, 26).get_luminance() > empty.get_pixel(76, 26).get_luminance() - 0.03:
		return _fail("Keep real headrests low and remove the false high silhouette on both panes")
	if empty.get_pixel(11, 8) != original.get_pixel(11, 8) or empty.get_pixel(84, 8) != original.get_pixel(84, 8):
		return _fail("Do not change the parked wagon's baked sky reflection")
	var surfaces := parked.mesh.surface_get_arrays(0)
	var vertices := surfaces[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var colors := surfaces[Mesh.ARRAY_COLOR] as PackedColorArray
	var count := Vector2i.ZERO
	var contrast := 0.0
	for i in vertices.size():
		var v := vertices[i]
		if absf(v.y - 0.11) > 0.0001 or absf(v.z) > 1.0 or absf(v.x) < 0.84:
			continue
		var warm := colors[i].r - colors[i].b
		if warm < 0.10:
			count.x += 1
			contrast += warm
		else:
			count.y += 1
	if mini(count.x, count.y) < 2 or contrast / float(count.x) > 0.082:
		return _fail("The parked wagon needs distinct graphite protection below its warm door shoulders")
	print("GSA_OTA_PARKED_WAGON_LOWER_CLADDING_PASS")
	print("Parked wagon vacant panes: front %.3f and side %.3f brighter at the old head." %
		[front_head, side_head])
	print("GSA_OTA_PARKED_WAGON_EMPTY_GLASS_PASS")
	return true


func _verify_glass(body: MeshInstance3D, hatch: bool) -> bool:
	var paint := body.material_override as ShaderMaterial
	if paint == null or paint.next_pass != null or paint.get_shader_parameter(&"albedo_atlas") != Glass.atlas():
		return _fail("Traffic paint must use the shared one-pass atlas")
	var atlas := Glass.atlas().get_image()
	if atlas.get_size() != Vector2i(128, 128) or not atlas.has_mipmaps():
		return _fail("The cabin atlas is not bounded, mipmapped, and neutral away from panes")
	if not _verify_neutral_atlas(atlas):
		return false
	var arrays := body.mesh.surface_get_arrays(0)
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var glass_vertices := 0
	var seen_panes := {}
	var rim_indices := {}
	for index in uv.size():
		var point := uv[index]
		if point.is_equal_approx(Glass.SOLID_UV) or Glass.door_tile(point) != -1 \
				or Glass.is_hood_texcoord(point):
			continue
		if point.distance_to(RIM_ORIGIN) <= 0.188:
			rim_indices[index] = true
			continue
		if point.y <= 0.0 or point.y >= 0.25:
			return _fail("Cabin UV left its opaque glass band")
		glass_vertices += 1
		seen_panes[int(point.x * 4.0)] = true
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var rim_triangles := 0
	for index in range(0, indices.size(), 3):
		var painted := int(rim_indices.has(indices[index])) + int(rim_indices.has(indices[index + 1])) + \
			int(rim_indices.has(indices[index + 2]))
		if painted != 0 and painted != 3:
			return _fail("A rim coordinate leaks onto a static body triangle")
		rim_triangles += int(painted == 3)
	if rim_triangles != 4 * (HATCH_WHEEL_SEGMENTS if hatch else SEDAN_WHEEL_SEGMENTS):
		return _fail("Exactly four authored hub fans must map to the spinning stamp")
	if glass_vertices < 24 or seen_panes.size() != 4:
		return _fail("Windscreen, backlight and both side pane treatments must remain mapped")
	var cabin := atlas.get_pixel(11, 17).get_luminance()
	var clearer := atlas.get_pixel(17, 17).get_luminance()
	var sky := atlas.get_pixel(17, 5).get_luminance()
	if clearer - cabin < 0.025 or sky - clearer < 0.045:
		return _fail("Painted windscreen lost its restrained driver and sky tones")
	var front_upper := atlas.get_pixel(17, 7).get_luminance()
	var front_lower := atlas.get_pixel(17, 25).get_luminance()
	var side_upper := atlas.get_pixel(65 + 14, 7).get_luminance()
	var side_lower := atlas.get_pixel(65 + 14, 25).get_luminance()
	print("Traffic cabin sky contrast: front %.3f; side %.3f" % [front_upper - front_lower, side_upper - side_lower])
	if front_upper - front_lower < 0.16 or side_upper - side_lower < 0.10 or maxf(front_upper, side_upper) > 0.58:
		return _fail("The painted sky band must read without turning the panes silver")
	print("GSA_OTA_TRAFFIC_CABIN_SKY_BAND_PASS")
	print("Traffic paint: shared opaque atlas, %d pane vertices and %d rotating rim triangles." %
		[glass_vertices, rim_triangles])
	return true


func _verify_door_panels(body: MeshInstance3D, hatch: bool) -> bool:
	var arrays := body.mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var uv := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var sizes := [0, 0]
	var style := 0 if hatch else 1
	for i in range(0, indices.size(), 3):
		var painted := 0
		for corner in 3:
			var idx := indices[i + corner]
			var tile := Glass.door_tile(uv[idx])
			if tile == -1:
				continue
			var vertex := vertices[idx]
			if tile != style or vertex.z < Glass.DOOR_SPAN.x - 0.0001 or \
					vertex.z > Glass.DOOR_SPAN.y + 0.0001 or absf(vertex.x) < 0.75:
				return _fail("Door texture strayed onto a wing, window, or opposite traffic style")
			painted += 1
		if painted != 0 and painted != 3:
			return _fail("Door texture must cover complete side triangles only")
		if painted == 3:
			sizes[int(vertices[indices[i]].x > 0.0)] += 1
	if sizes[0] < 4 or sizes[0] != sizes[1]:
		return _fail("Both flanks must carry equally batched traffic door details")
	var atlas := Glass.atlas().get_image()
	var start := Vector2i(Glass.PANEL_START + Vector2(0, style * Glass.PANEL_ROW))
	var center_line := atlas.get_pixel(start.x + 26, start.y + 12).get_luminance()
	var clear_panel := atlas.get_pixel(start.x + 17, start.y + 12).get_luminance()
	var handle := atlas.get_pixel(start.x + (41 if hatch else 45), start.y + 4).get_luminance()
	var second_latch := atlas.get_pixel(start.x + 22, start.y + 4).get_luminance()
	print("Door atlas %s: %d triangles per flank, center/seam %.3f, clear panel %.3f, latch %.3f." %
		["hatch" if hatch else "sedan", sizes[0], center_line, clear_panel, handle])
	if clear_panel < 0.97 or handle > 0.72 or \
			(hatch and (center_line < 0.97 or second_latch < 0.97)) or \
			(not hatch and (center_line > 0.79 or second_latch > 0.72)):
		return _fail("The hatch needs one long door and the sedan two shorter doors")
	print("GSA_OTA_TRAFFIC_DOOR_PRESSINGS_PASS")
	return true


func _verify_sedan_sill_finish() -> bool:
	var legacy := Glass._with_sedan_grips(Glass._legacy_moving_image())
	var finish := Glass.atlas().get_image()
	var parked := Glass.empty_cabin_atlas().get_image()
	var origin := Vector2i(Glass.PANEL_START + Vector2(0, Glass.PANEL_ROW))
	var lower := Rect2i(origin + Vector2i(4, 16), Vector2i(44, 8))
	var step := [1, 2, 4]
	var meaningful_darkening := 0
	for level in range(legacy.get_mipmap_count() + 1):
		var start := legacy.get_mipmap_offset(level)
		var size := Glass.ATLAS_SIZE >> level
		var l := legacy.get_data()
		var f := finish.get_data()
		if level >= step.size():
			if l.slice(start, start + size * size * 3) != f.slice(start, start + size * size * 3):
				return _fail("Sedan sill changed the coarse shared atlas mip")
			continue
		var divisor: int = step[level]
		for y in size:
			for x in size:
				var at := start + (y * size + x) * 3
				var local := Vector2i(x, y) * divisor
				if not lower.has_point(local):
					for c in 3:
						if l[at+c] != f[at+c]:
							return _fail("Sedan sill escaped its lower door tile")
				elif level == 0:
					if parked.get_pixelv(local) != legacy.get_pixelv(local):
						return _fail("Moving sedan sill changed the parked estate's door finish")
					if l[at]-f[at] >= 22:
						meaningful_darkening += 1
	if meaningful_darkening < 110 or meaningful_darkening > 280:
		return _fail("The sedan needs a tapered sill behind the original door seams")
	print("GSA_OTA_SEDAN_SILL_FINISH_PASS")
	return true


func _verify_roll(car: CharacterBody3D) -> bool:
	var other := current_scene.get_node(TRAFFIC_NAMES[0]) as CharacterBody3D
	var shell := car.get_node(BODY_NAMES[1]) as MeshInstance3D
	var control := other.get_node(BODY_NAMES[0]) as MeshInstance3D
	if shell.material_override != control.material_override:
		return _fail("Ambient cars duplicated the common material to rotate their wheels")
	car.set_physics_process(false)
	other.set_physics_process(false)
	var other_basis: Vector2 = control.get_instance_shader_parameter(&"wheel_basis")
	var control_lamp: float = control.get_instance_shader_parameter(&"brake_level")
	var raw_pitch: Variant = control.get_instance_shader_parameter(&"chassis_pitch_basis")
	if not raw_pitch is Vector2:
		return _fail("Each car needs an independent neutral suspension basis")
	var control_pitch: Vector2 = raw_pitch
	# Only this engine assertion stages the car at its existing route seam;
	# the ordinary-camera captures above never alter traffic positions.
	car._distance = car._route_length - 0.04
	car.position = car._sample(car._distance)
	car._face(car._distance)
	await physics_frame
	await physics_frame
	var start := car.position
	var angle: float = car._wheel_angle
	car._physics_process(1.0 / 60.0)
	var traveled := start.distance_to(car.position)
	var turn := fposmod(car._wheel_angle - angle, TAU)
	if car._distance > 0.05 or traveled < 0.055 or traveled > 0.09 or \
			absf(turn - traveled / car.VehicleArt.WHEEL_RADIUS) > 0.0001:
		return _fail("Route wrap did not produce one physical step of rim rotation: %.5f m, %.5f rad, offset %.5f" %
			[traveled, turn, car._distance])
	var basis := Vector2.from_angle(car._wheel_angle)
	if not basis.is_equal_approx(shell.get_instance_shader_parameter(&"wheel_basis")) or \
			not other_basis.is_equal_approx(control.get_instance_shader_parameter(&"wheel_basis")):
		return _fail("Rolling basis was not published independently per traffic car")
	# Place a real obstacle ahead. The existing forward sweep must stop both
	# the vehicle and its rim phase without any visual-only stop condition.
	var obstacle := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1, 1, 0.2)
	collider.shape = box
	obstacle.add_child(collider)
	current_scene.add_child(obstacle)
	obstacle.global_position = car.global_position + (-car.basis.z) * 2.4
	obstacle.rotation.y = car.rotation.y
	await physics_frame
	await physics_frame
	var blocked_position := car.position
	var blocked_offset: float = car._distance
	var blocked_angle: float = car._wheel_angle
	for sample in 7:
		car._physics_process(1.0 / 60.0)
		var level: float = shell.get_instance_shader_parameter(&"brake_level")
		if absf(level - minf(1.0, float(sample + 1) * 12.5 / 60.0)) > 0.001:
			return _fail("Ambient brake lenses did not brighten at the real obstruction")
	if not is_equal_approx(float(control.get_instance_shader_parameter(&"brake_level")), control_lamp):
		return _fail("Braking one car must not light up another shared-material car")
	if car.position != blocked_position or car._distance != blocked_offset or car._wheel_angle != blocked_angle or \
			not basis.is_equal_approx(shell.get_instance_shader_parameter(&"wheel_basis")):
		return _fail("An obstructed ambient car moved or kept winding its rims")
	var brake_pitch: float = car._chassis_pitch
	var pitch_basis: Vector2 = shell.get_instance_shader_parameter(&"chassis_pitch_basis")
	if brake_pitch > -0.024 or brake_pitch < -0.0281 or not pitch_basis.is_equal_approx(Vector2.from_angle(brake_pitch)):
		return _fail("The sprung nose did not lower during the accepted-movement stop")
	for sample in 35:
		car._physics_process(1.0 / 60.0)
	if absf(car._chassis_pitch) > 0.001 or car.position != blocked_position or car._wheel_angle != blocked_angle:
		return _fail("Suspension must settle at a stationary stop with the tire contact unchanged")
	obstacle.queue_free()
	await physics_frame
	await physics_frame
	car._physics_process(1.0 / 60.0)
	if car.position.distance_to(blocked_position) < 0.045 or is_equal_approx(car._wheel_angle, blocked_angle):
		return _fail("Traffic wheels did not resume turning when the obstruction cleared")
	var fading: float = shell.get_instance_shader_parameter(&"brake_level")
	if fading <= 0.0 or fading >= 1.0:
		return _fail("Ambient brake lenses did not start to release when traffic resumed")
	for sample in 10:
		car._physics_process(1.0 / 60.0)
	if not is_zero_approx(float(shell.get_instance_shader_parameter(&"brake_level"))):
		return _fail("Ambient brake lenses did not switch off after rolling")
	var launch_pitch: float = car._chassis_pitch
	if launch_pitch < 0.015 or launch_pitch > 0.0241 or \
			not control_pitch.is_equal_approx(control.get_instance_shader_parameter(&"chassis_pitch_basis")):
		return _fail("Pull-away should ease the nose up without changing another vehicle")
	for sample in 35:
		car._physics_process(1.0 / 60.0)
	if absf(car._chassis_pitch) > 0.001:
		return _fail("The nose did not settle after returning to a straight cruise")
	print("Traffic suspension: %.3f rad braking / %.3f rad pulling away; same fixed tire patch." %
		[brake_pitch, launch_pitch])
	print("GSA_OTA_TRAFFIC_BRAKE_PITCH_PASS")
	print("GSA_OTA_AMBIENT_BRAKE_LAMPS_PASS")
	print("Traffic wheel roll: %.3f m seam step, %.3f rad; stopped across seven blocked steps, resumed clear." %
		[traveled, turn])
	return true


func _report_hubs(car: CharacterBody3D, style: String, frame: int) -> void:
	var camera := root.get_camera_3d()
	var side := signf(car.to_local(camera.global_position).x)
	for axle: float in [-1.2, 1.2]:
		var origin := Vector3(side * 0.949, -0.33, axle)
		var center := camera.unproject_position(car.to_global(origin))
		var around_y := camera.unproject_position(car.to_global(origin - Vector3.UP * 0.174)) - center
		var around_z := camera.unproject_position(car.to_global(origin + Vector3.BACK * 0.174)) - center
		print("TRAFFIC_ROLL_FRAME %s %d %.1f %s %s %s" %
			[style, frame, axle, center, around_y, around_z])


func _save_capture(filename: String) -> bool:
	var shot := root.get_texture().get_image()
	if shot == null or shot.is_empty() or shot.save_png(_output.path_join(filename)) != OK:
		return _fail("Could not save ordinary traffic camera view")
	return true


func _verify_camera_view(car: CharacterBody3D) -> bool:
	var camera := root.get_camera_3d()
	if camera != current_scene.get_node("Camera"):
		return _fail("Traffic art capture replaced the live street camera")
	var screen := root.get_visible_rect()
	var low := Vector2.INF
	var high := -Vector2.INF
	for x in [-0.94, 0.94]:
		for y in [-0.67, 0.74]:
			for z in [-1.97, 1.97]:
				var at := car.to_global(Vector3(x, y, z))
				if camera.is_position_behind(at):
					return _fail("Traffic is behind the ordinary review camera")
				var p := camera.unproject_position(at)
				low = low.min(p)
				high = high.max(p)
	var area := Rect2(low, high - low)
	var projected_width := area.size.x / screen.size.x
	if projected_width < 0.07 or projected_width > 0.45 or not screen.grow(-6.0).encloses(area):
		return _fail("Traffic lacks a complete readable normal-camera silhouette: %s." % area)
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, car.global_position + Vector3.UP * 0.25)
	ray.exclude = [car.get_rid()]
	if not car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return _fail("Scene geometry occludes the traffic review subject")
	print("Traffic %s covers %.1f%% of the ordinary viewport width." % [car.name, projected_width * 100.0])
	return true


func _fail(message: String) -> bool:
	push_error(message)
	quit(1)
	return false
