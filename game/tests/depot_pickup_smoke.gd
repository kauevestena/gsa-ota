extends "res://tests/drive_loop_smoke.gd"
## Authentic keyboard walking and driving. Headless covers the original
## route; optional renderer review begins from a staged East Street mark.

const Pickup = preload("res://street/street_service_pickup.gd")
const RimAtlas = preload("res://street/street_traffic_glass.gd")
const WALK_MARK := Vector3(19.56, 0.93, 15.28)
const WALK_SIDE := Vector3(15.08, 0.93, 14.68)
const PARKING := Vector3(16.56, 0.67, 10.8)
const PARCEL := Vector3(1.88, 1.54, 4.12)
const CHASE_MARK := Vector2(19, 10.30)
const WAGON_PARKING := Vector3(16.62, 0.67, -7.2)
const WAGON_PARCEL := Vector3(1.898, 1.432, 3.916)
const PICKUP_BODY_TRIANGLES := 724
const PICKUP_WHEEL_TUB_TRIANGLES := 44
const PICKUP_MIRROR_TRIANGLES := 64
const PICKUP_CAB_GUARD_TRIANGLES := 36
const PICKUP_REAR_STEP_EXTRA_TRIANGLES := 6
const PICKUP_WIPER_TRIANGLES := 8
const PICKUP_LAMP_SEAL_TRIANGLES := 16
const PICKUP_FUEL_FLAP_TRIANGLES := 22
const PICKUP_PLATE_TRIANGLES := 54
const PICKUP_WHEEL_TRIANGLES := 4 * (12 - 10) * 8
const PICKUP_DOOR_RETURN_TRIANGLES := 12
const PICKUP_TRIANGLES := PICKUP_BODY_TRIANGLES + PICKUP_MIRROR_TRIANGLES + PICKUP_WHEEL_TUB_TRIANGLES + PICKUP_CAB_GUARD_TRIANGLES + PICKUP_REAR_STEP_EXTRA_TRIANGLES + PICKUP_WIPER_TRIANGLES + PICKUP_LAMP_SEAL_TRIANGLES + PICKUP_FUEL_FLAP_TRIANGLES + PICKUP_PLATE_TRIANGLES + PICKUP_WHEEL_TRIANGLES + PICKUP_DOOR_RETURN_TRIANGLES

var _stock := "--baseline" in OS.get_cmdline_user_args()
var _short_review := "--short-review" in OS.get_cmdline_user_args()
var _output := OS.get_environment("GSA_OTA_STREET_CAPTURE")
var _minimum_lane_gap := INF
var _minimum_wagon_gap := INF


func _run() -> void:
	if not _output.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Pickup image needs a renderer")
		return
	await _street()
	var pickup := current_scene.get_node_or_null("DepotServicePickup") as StaticBody3D
	if not _stock and not _verify_pickup(pickup):
		return
	if not _stock and not _verify_pickup_wipers(pickup):
		return
	if not _stock and not _verify_rebuilt_body(pickup):
		return
	if not _stock and not _verify_pickup_mirrors(pickup):
		return
	var walker := current_scene.get_node("Walker") as CharacterBody3D
	if not _stock and not _short_review:
		if not _verify_wagon():
			return
		walker.global_position = Vector3(19.3, 0.93, -2.7)
		await _ticks(36)
		if not await _capture("wagon", 0.10, WAGON_PARKING):
			return
		walker.global_position = Vector3(15.08, 0.93, -3.6)
		await _ticks(3)
		var before_wagon := walker.position
		_key(KEY_W, true)
		await _ticks(100)
		_key(KEY_W, false)
		if before_wagon.z - walker.position.z < 6.0 or absf(walker.position.x - before_wagon.x) > 0.04:
			_fail("The wagon must leave the entire curbside footway usable")
			return
		print("Parked wagon: walked %.3f m alongside the body." % (before_wagon.z - walker.position.z))
	walker.global_position = WALK_MARK
	await _ticks(36)
	if not await _capture("walk", 0.10):
		return
	if not _stock and not _short_review:
		walker.global_position = WALK_SIDE
		await _ticks(2)
		var start := walker.position
		_key(KEY_W, true)
		await _ticks(94)
		_key(KEY_W, false)
		if start.z - walker.position.z < 6.0 or absf(walker.position.x - start.x) > 0.04:
			_fail("Surveyor could not walk past the complete cargo flank")
			return
		var walked := start.z - walker.position.z
		walker.global_position = Vector3(WALK_SIDE.x, 0.93, PARKING.z)
		await _ticks(4)
		_key(KEY_D, true)
		await _ticks(24)
		_key(KEY_D, false)
		if walker.position.x < 15.30 or walker.position.x > 15.54:
			_fail("Player did not physically stop at the parked pickup's flank: %s" % walker.position)
			return
		_key(KEY_E, true)
		await _ticks(4)
		_key(KEY_E, false)
		var survey := current_scene.get_node("SurveyCar") as SurveyCar
		if survey.occupied:
			_fail("Parked scenery became an alternate survey mount")
			return
		print("Depot pickup: walked %.3f m beside it; actual walker stopped at x %.3f." %
			[walked, walker.position.x])
	await _street()
	var car := current_scene.get_node("SurveyCar") as SurveyCar
	if _short_review:
		# Narrow the render job to the east passage. No camera transform or
		# motion is staged; both variants still board, steer and drive.
		car.position = Vector3(19.03, 0.67, 2.1)
		car.rotation.y = PI
		walker = current_scene.get_node("Walker") as CharacterBody3D
		walker.position = car.to_global(Vector3(2.0, 0.26, 2.0))
		await _ticks(4)
	_key(KEY_E, true)
	await _ticks(4)
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, car):
		_fail("Could not E-board from the chosen street start")
		return
	var clearance_sample := _sample_pickup_clearance.bind(car)
	physics_frame.connect(clearance_sample)
	for i in range(0 if _short_review else 7):
		if not await _drive_toward(car, ROUTE[i]):
			_fail("Could not reach the east review corridor by keyboard")
			return
	if not await _drive_toward(car, CHASE_MARK):
		_fail("Could not reach the ordinary chase viewing mark")
		return
	if not await _capture("chase", 0.09):
		return
	if not await _drive_toward(car, ROUTE[7]):
		_fail("Could not drive past the loaded depot curb")
		return
	if not is_finite(_minimum_lane_gap) or _minimum_lane_gap < 0.32:
		_fail("The actual keyboard-driven survey path lacks safe pickup clearance: %.3f m" % _minimum_lane_gap)
		return
	if not _stock and not _short_review:
		if not is_finite(_minimum_wagon_gap) or _minimum_wagon_gap < 0.32:
			_fail("The actual driven route lacks safe wagon clearance: %.3f m" % _minimum_wagon_gap)
			return
		print("Parked wagon: %.3f m min gap to the keyboard-driven survey car." % _minimum_wagon_gap)
		print("GSA_OTA_PARKED_WAGON_PASS")
	for key: Key in [KEY_W, KEY_A, KEY_D, KEY_SPACE]:
		_key(key, false)
	print("Depot pickup drive %.3f m, minimum lane gap %.3f m, final car transform %s." %
		[_distance_m, _minimum_lane_gap, car.global_transform])
	physics_frame.disconnect(clearance_sample)
	await _before_review_leaves_street()
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if not _output.is_empty():
		await RenderingServer.frame_post_draw
	print("GSA_OTA_DEPOT_PICKUP_PASS")
	quit()


# Variants that exercise live audio may retire it while Street is still owned.
func _before_review_leaves_street() -> void:
	pass


func _verify_pickup_wipers(pickup: StaticBody3D) -> bool:
	var shell := pickup.get_node("ServicePickupBody") as MeshInstance3D
	var faces := shell.mesh.get_faces()
	var first := faces.size() - (PICKUP_WIPER_TRIANGLES + PICKUP_FUEL_FLAP_TRIANGLES + PICKUP_PLATE_TRIANGLES) * 3
	var means := [0.0, 0.0]
	for i in PICKUP_WIPER_TRIANGLES * 3:
		var p := faces[first + i]
		var glass_z := lerpf(-0.87, -0.465, inverse_lerp(0.263, 0.866, p.y))
		if absf(p.x) > 0.50 or p.y < 0.33 or p.y > 0.49 or glass_z - p.z < 0.005 or glass_z - p.z > 0.010:
			_fail("Each parked wiper must stay on the original lower windscreen.")
			return false
		var arm := int(i / 12.0)
		means[arm] += p.x / 12.0
	if means[0] >= -0.15 or means[1] <= 0.10:
		_fail("The parked wiper pair must occupy different halves of the windscreen.")
		return false
	print("GSA_OTA_PICKUP_WIPERS_PASS 8")
	return true


func _verify_pickup_fender_press(mesh: ArrayMesh) -> bool:
	var faces: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for side: float in [-1.0, 1.0]:
		for axle: float in [-1.2, 1.2]:
			var edge_x := lerpf(0.835, 0.864, 0.66 / 1.13) if axle < 0.0 else 0.866
			var press := Vector3(side * (edge_x + 0.016), 0.132, axle)
			var cut := Vector3(side * (edge_x - 0.028), 0.037, axle)
			var shoulder := Vector3(side * edge_x,
				lerpf(0.244, 0.272, 0.66 / 1.13) if axle < 0.0 else 0.247, axle)
			var witnessed := [false, false, false]
			for point in faces:
				if point.distance_squared_to(press) < 1e-9:
					witnessed[0] = true
				if point.distance_squared_to(cut) < 1e-9:
					witnessed[1] = true
				if point.distance_squared_to(shoulder) < 1e-9:
					witnessed[2] = true
			if not witnessed.all(func(yes: bool) -> bool: return yes):
				_fail("The raised fender section changed an original tire opening or belt: %s" % [witnessed])
				return false
	print("GSA_OTA_DEPOT_PICKUP_FENDER_PRESS_PASS")
	return true


func _verify_rebuilt_body(original: StaticBody3D) -> bool:
	var rebuilt := Pickup.new().make_pickup()
	var original_mesh := original.get_node("ServicePickupBody") as MeshInstance3D
	var rebuilt_mesh := rebuilt.get_node("ServicePickupBody") as MeshInstance3D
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


func _street() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed


func _verify_pickup(pickup: StaticBody3D) -> bool:
	if pickup == null or not pickup.global_position.is_equal_approx(PARKING) or 			current_scene.get_node_or_null("TrafficWest") == null or current_scene.get_node_or_null("TrafficEast") == null:
		_fail("Change neither the parked art placement nor the two live traffic actors")
		return false
	var meshes := pickup.find_children("*", "MeshInstance3D", true, false)
	var colliders := pickup.find_children("*", "CollisionShape3D", false, false)
	if meshes.size() != 1 or colliders.size() != 1 or meshes[0].mesh.get_surface_count() != 1:
		_fail("Depot pickup needs one art draw and one static street collider")
		return false
	var faces := (meshes[0].mesh as Mesh).get_faces()
	if faces.size() != PICKUP_TRIANGLES * 3 or not (colliders[0].shape as BoxShape3D).size.is_equal_approx(PARCEL):
		_fail("Depot pickup changed its fixed mesh budget or grew its footprint")
		return false
	var low := -INF
	var rail := -INF
	var roof_extent := -INF
	for point in faces:
		if point.z > 0.75 and point.z < 1.93 and absf(point.x) < 0.64 and not _inside_tub(point):
			low = maxf(low, point.y)
		if point.z > 0.75 and absf(point.x) > 0.7:
			rail = maxf(rail, point.y)
		if point.y > 0.65 and not _inside_cab_guard(point):
			roof_extent = maxf(roof_extent, point.z)
	if low > -0.02 or rail - low < 0.26 or roof_extent > 0.39:
		_fail("The pickup must have an open depressed bed and independent short cab: %s" % [Vector3(low, rail, roof_extent)])
		return false
	if not _verify_cab_guard(faces) or not _verify_wheel_tubs(faces) or not _verify_pickup_fender_press(meshes[0].mesh as ArrayMesh):
		return false
	if not _verify_tool_chest(meshes[0].mesh as ArrayMesh) or not _verify_chest_catches(meshes[0].mesh as ArrayMesh) or not _verify_stamped_tailgate(meshes[0].mesh as ArrayMesh):
		return false
	if not _verify_pressed_pickup_roof(meshes[0].mesh as ArrayMesh, colliders[0] as CollisionShape3D):
		return false
	if not _verify_pickup_bonnet(meshes[0].mesh as ArrayMesh):
		return false
	if not _verify_pickup_rear_step(meshes[0].mesh as ArrayMesh):
		return false
	if not _verify_pickup_front_apron(meshes[0].mesh as ArrayMesh):
		return false
	if not _verify_pickup_grille(meshes[0].mesh as ArrayMesh):
		return false
	if not _verify_pickup_rim_stamp(meshes[0] as MeshInstance3D):
		return false
	if not _verify_worn_door_pulls(meshes[0].mesh as ArrayMesh):
		return false
	if not _verify_unlit_pickup_lenses(meshes[0].mesh as ArrayMesh) or not _verify_pickup_lamp_seals(meshes[0].mesh as ArrayMesh):
		return false
	print("Depot pickup: %d triangles/one surface; open bed depth %.3f m, cab ends z %.3f m." %
		[faces.size() / 3, rail - low, roof_extent])
	return true


func _verify_cab_guard(faces: PackedVector3Array) -> bool:
	var count := 0
	var supports := [0, 0]
	var crossbar_top := 0.0
	var crossbar_bottom := INF
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		if not (_inside_cab_guard(a) and _inside_cab_guard(b) and _inside_cab_guard(c)):
			continue
		count += 1
		var low := minf(a.y, minf(b.y, c.y))
		var high := maxf(a.y, maxf(b.y, c.y))
		if low < Pickup.RAIL_HEIGHT and high > 0.6:
			supports[0 if a.x < 0.0 else 1] += 1
		if minf(a.x, minf(b.x, c.x)) < -0.55 and maxf(a.x, maxf(b.x, c.x)) > 0.55:
			crossbar_top = maxf(crossbar_top, high)
			crossbar_bottom = minf(crossbar_bottom, low)
	if count != PICKUP_CAB_GUARD_TRIANGLES or supports[0] < 4 or supports[1] < 4 \
			or crossbar_bottom < 0.59 or crossbar_top < 0.66 or crossbar_top > 0.70:
		_fail("Depot pickup guard needs two rail anchors and a low enclosed crossbar: %s" % [[count, supports, crossbar_bottom, crossbar_top]])
		return false
	print("GSA_OTA_PICKUP_CAB_GUARD_PASS ", count)
	return true


func _inside_cab_guard(v: Vector3) -> bool:
	return absf(v.x) < .710 and v.y > .23 and v.y < .70 and v.z > .38 and v.z < .487


func _inside_tub(v: Vector3) -> bool:
	return absf(v.x) >= Pickup.BED_TUB_INSET - 0.0002 and absf(v.x) < 0.707 and \
		absf(v.z - 1.2) < 0.381 and v.y >= Pickup.BED_FLOOR - 0.0002 and v.y < 0.140


func _verify_wheel_tubs(faces: PackedVector3Array) -> bool:
	var each := PackedInt32Array([0, 0])
	var peak := PackedFloat32Array([Pickup.BED_FLOOR, Pickup.BED_FLOOR])
	for offset in range(0, faces.size(), 3):
		var a := faces[offset]
		var side := 0 if a.x < 0.0 else 1
		var in_tub := true
		for j in 3:
			var v := faces[offset+j]
			in_tub = in_tub and (v.x < 0.0) == (a.x < 0.0) and _inside_tub(v)
		if not in_tub:
			continue
		each[side] += 1
		for j in 3:
			var v := faces[offset+j]
			peak[side] = maxf(peak[side], v.y)
			if v.y > Pickup.BED_FLOOR + 0.166 and absf(v.z - 1.2) > 0.0001:
				_fail("The pressed wheel housing peak must align with the rear axle")
				return false
	if each[0] != 22 or each[1] != 22 or not is_equal_approx(peak[0], peak[1]) or \
			not is_equal_approx(peak[0], Pickup.BED_FLOOR + 0.168):
		_fail("Expected two 22-triangle axle caps below the rails: %s / %s" % [each, peak])
		return false
	print("GSA_OTA_PICKUP_WHEEL_TUBS_PASS 2 x 22, 0.168 m over floor, 1.06 m between covers")
	return true


func _verify_pickup_rim_stamp(body: MeshInstance3D) -> bool:
	var actual: Image = body.material_override.albedo_texture.get_image()
	var shared := RimAtlas.atlas().get_image()
	var bytes := actual.get_data()
	var stock := RimAtlas.without_sedan_grips(shared).get_data()
	if Pickup._read_pickup_atlas(shared) != bytes or Pickup._build_pickup_atlas_bytes(shared) != bytes \
			or not Pickup._read_pickup_atlas(shared, "res://street/missing_pickup_art_cache.zst").is_empty():
		_fail("Baked pickup atlas, original generator and fallback must agree")
		return false
	if bytes.size() != stock.size():
		_fail("Pickup atlas dimensions or mip levels changed")
		return false
	for mip in 8:
		var side := RimAtlas.ATLAS_SIZE >> mip
		var offset := actual.get_mipmap_offset(mip)
		var divisor := float(1 << mip)
		for y in side:
			for x in side:
				var front := mip < 4 and y < (RimAtlas.CELL_SIZE >> mip) and x < (RimAtlas.CELL_SIZE >> mip) - 1
				var rim := mip < 4 and x >= ceili(4.0 / divisor) and x < (60 >> mip) and y >= ceili(68.0 / divisor) and y < (124 >> mip)
				var rear := mip < 4 and x >= ceili(36.0 / divisor) and x < (60 >> mip) and y < (RimAtlas.CELL_SIZE >> mip)
				var at := offset + (y * side + x) * 3
				if not front and not rim and not rear and (bytes[at] != stock[at] or bytes[at+1] != stock[at+1] or bytes[at+2] != stock[at+2]):
					_fail("Pickup detail paint leaked outside its glass or rim tile")
					return false
	# Both rear channels should preserve their taller dark runner and
	# quieter edge highlight. The original sky and gasket stay outside.
	for x in [41, 54]:
		var dark := actual.get_pixel(x, 10).get_luminance()
		var edge := actual.get_pixel(x + 1, 10).get_luminance()
		if edge - dark < 0.095 or shared.get_pixel(x, 10).get_luminance() - dark < 0.050:
			_fail("Pickup rear slider does not read as two quiet glass tracks")
			return false
	if actual.get_pixel(38, 1) != shared.get_pixel(38, 1) or actual.get_pixel(58, 30) != shared.get_pixel(58, 30):
		_fail("Pickup rear slider tinted the old pane edge")
		return false
	print("GSA_OTA_PICKUP_REAR_SLIDER_PASS 2")
	var center := RimAtlas.RIM_ORIGIN * RimAtlas.ATLAS_SIZE
	for i in 4:
		var radial := Vector2.DOWN.rotated(-float(i) * TAU / 4.0 - 0.26)
		var vent := Vector2i((center + radial * 0.57 * 24.0).floor())
		var lip := Vector2i((center + radial * 0.87 * 24.0).floor())
		if actual.get_pixelv(vent).r > 0.27 or actual.get_pixelv(lip).r < 0.86:
			_fail("Each of the four stamped vent recesses needs a distinct outer steel lip")
			return false
	print("GSA_OTA_PICKUP_STAMPED_HUB_PASS 4")
	return true


func _verify_pickup_grille(mesh: ArrayMesh) -> bool:
	var data := mesh.surface_get_arrays(0)
	var vertices := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var bands := {"303630": 0, "777c6e": 0, "2b312c": 0,
		"a0a190": 0, "2d322c": 0, "858a7c": 0, "343931": 0}
	for i in range(0, indices.size(), 3):
		var central := true
		for j in 3:
			var p := vertices[indices[i + j]]
			central = central and absf(p.x) < 0.390 and p.y > -0.014 and p.y < 0.152 \
				and p.z > -2.053 and p.z < -2.047
		if not central:
			continue
		var finish := colors[indices[i]].to_html(false)
		if not bands.has(finish):
			_fail("The original grille faces must not overlap the new grille.")
			return false
		for j in 3:
			var at := indices[i + j]
			if colors[at].a != 1.0 or colors[at].to_html(false) != finish or normals[at].z > -0.99:
				_fail("Each grille strip needs one opaque, forward-facing finish.")
				return false
		bands[finish] += 1
	for band: String in bands:
		if bands[band] != 2:
			_fail("The pickup grille needs three steel slats set between four dark bands.")
			return false
	print("GSA_OTA_PICKUP_SLATTED_GRILLE_PASS")
	return true


func _verify_worn_door_pulls(mesh: ArrayMesh) -> bool:
	var data := mesh.surface_get_arrays(0)
	var vertices := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var tones := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var sides := Vector2i.ZERO
	for i in range(0, indices.size(), 3):
		var marked := 0
		var side := signf(vertices[indices[i]].x)
		for j in 3:
			var point := indices[i+j]
			var v := vertices[point]
			if not is_equal_approx(v.x * side, 0.869) 					or not (is_equal_approx(v.y, 0.164) or is_equal_approx(v.y, 0.193)) 					or not (is_equal_approx(v.z, 0.005) or is_equal_approx(v.z, 0.153)):
				continue
			marked += 1
			var upper := v.y > 0.18
			var bright := v.z < 0.08
			var finish := ("aaa692" if bright else "77786c") if upper else ("404038" if bright else "353630")
			if tones[point].a != 1.0 or tones[point].to_html(false) != finish or normals[point].x * side < 0.99:
				_fail("The pickup pull must stay an opaque, outward-facing worn finish.")
				return false
		if marked == 3:
			sides += Vector2i(1, 0) if side < 0.0 else Vector2i(0, 1)
	if sides != Vector2i(2, 2):
		_fail("Each pull must keep its original two existing door triangles.")
		return false
	print("GSA_OTA_PICKUP_WORN_PULLS_PASS")
	return true


func _verify_chest_catches(mesh: ArrayMesh) -> bool:
	var a := mesh.surface_get_arrays(0)
	var pts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var ids: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var count := Vector2i.ZERO
	for i in range(0, ids.size(), 3):
		var ink := colors[ids[i]].to_html(false)
		if ink not in ["303632", "838e81"]:
			continue
		for corner in 3:
			var at := ids[i + corner]
			var point := pts[at]
			var z := lerpf(0.736, 0.712, inverse_lerp(Pickup.BED_FLOOR + 0.001, 0.251, point.y))
			z += 0.002 if ink == "303632" else 0.004
			if colors[at].to_html(false) != ink or normals[at].z < 0.99 or \
					minf(absf(point.x + 0.46), absf(point.x + 0.03)) > 0.0641 or \
					point.y < 0.1259 or point.y > 0.2241 or absf(point.z - z) > 0.0001 or \
					not uv[at].is_equal_approx(Pickup.Glass.SOLID_UV):
				_fail("Toolbox catch escaped the original rear face")
				return false
		count[0 if ink == "303632" else 1] += 1
	if count != Vector2i(4, 4):
		_fail("Use two flush two-tone toolbox catches and no separate draw")
		return false
	print("GSA_OTA_PICKUP_CHEST_CATCHES_PASS")
	return true


func _verify_tool_chest(mesh: ArrayMesh) -> bool:
	var arrays := mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var tones := arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var directions := {}
	for i in range(0, indices.size(), 3):
		var marked := 0
		for corner in 3:
			var j := indices[i + corner]
			var shade := tones[j].to_html(false)
			if shade not in ["414641", "737970", "838578"]:
				continue
			marked += 1
			var p := vertices[j]
			if (p.x < -0.619 or p.x > 0.129 or p.y < -0.037 or p.y > 0.267
					or p.z < 0.362 or p.z > 0.737):
				_fail("The toolbox escaped the cab-side corner of the cargo bed")
				return false
		if marked == 0:
			continue
		if marked != 3:
			_fail("The cargo case paint escaped its own faces")
			return false
		var normal := normals[indices[i]]
		var side := "lid" if normal.y > 0.80 else ("back" if normal.z > 0.80 else ("right" if normal.x > 0.80 else "left"))
		directions[side] = directions.get(side, 0) + 1
	if directions != {"lid": 2, "back": 2, "right": 2, "left": 2}:
		_fail("The cab-side toolbox must keep four opaque faces and the open bed")
		return false
	print("GSA_OTA_PICKUP_TOOL_CHEST_PASS")
	return true


func _verify_pickup_rear_step(mesh: ArrayMesh) -> bool:
	var bank := mesh.surface_get_arrays(0)
	var pts: PackedVector3Array = bank[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = bank[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = bank[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = bank[Mesh.ARRAY_INDEX]
	var count := Vector4i.ZERO
	var tones := [Color("#3d443c"), Color("#787d6e"), Color("#666e61"),
		Color("#373e37"), Color("#626c5f")]
	for i in range(0, indices.size(), 3):
		var painted := 0
		for j in 3:
			var corner := indices[i+j]
			if not tones.any(func(t: Color) -> bool: return t.is_equal_approx(colors[corner])):
				continue
			var v := pts[corner]
			if absf(v.x) > 0.80001 or v.y < -0.15901 or v.y > -0.08199 or v.z < 1.97499 or v.z > 2.05801:
				_fail("Rear step escaped its original pickup bumper envelope")
				return false
			painted += 1
		if painted == 0:
			continue
		if painted != 3:
			_fail("Rear step paint touched a stock pickup triangle")
			return false
		var normal := normals[indices[i]]
		if normal.y > 0.99:
			count.y += 1
		elif normal.z > 0.99:
			count.x += 1
		elif normal.x < -0.20 and normal.z > 0.65:
			count.z += 1
		elif normal.x > 0.20 and normal.z > 0.65:
			count.w += 1
	if count != Vector4i(2, 2, 2, 2):
		_fail("The rear step needs a front face, tread and two rolled corners: %s" % [count])
		return false
	print("GSA_OTA_PICKUP_REAR_STEP_PASS 8")
	return true


func _verify_pickup_front_apron(mesh: ArrayMesh) -> bool:
	var data := mesh.surface_get_arrays(0)
	var points := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var tones := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var top := 0.0
	var bottom := 0.0
	var high_luma := 0.0
	var low_luma := 1.0
	var faces := 0
	for i in range(0, indices.size(), 3):
		var nose := true
		for j in 3:
			var k := indices[i + j]
			var p := points[k]
			nose = nose and p.z < -2.05 and normals[k].z < -0.98 and p.y < -0.06 and p.y > -0.17
		if not nose:
			continue
		faces += 1
		for j in 3:
			var k := indices[i + j]
			var p := points[k]
			if p.y > -0.085:
				top = maxf(top, absf(p.x))
				high_luma = maxf(high_luma, tones[k].get_luminance())
			elif p.y < -0.145:
				bottom = maxf(bottom, absf(p.x))
				low_luma = minf(low_luma, tones[k].get_luminance())
	if faces != 2 or top < 0.710 or bottom < 0.630 or top - bottom < 0.055 or high_luma - low_luma < 0.20:
		_fail("The pickup needs a tapered pressed apron on two original front triangles.")
		return false
	return true


func _verify_pickup_bonnet(mesh: ArrayMesh) -> bool:
	var envelope := AABB(Vector3(-0.949, -0.67, -2.058), Vector3(1.898, 1.54738, 4.116))
	if mesh.get_faces().size() != PICKUP_TRIANGLES * 3 or not mesh.get_aabb().is_equal_approx(envelope):
		_fail("The pickup bonnet must retain the exact original body budget and envelope")
		return false
	var data := mesh.surface_get_arrays(0)
	var points := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var colors := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var hood := 0
	var hood_low := INF
	var crown := 0
	var shoulders := Vector2i.ZERO
	for i in range(0, indices.size(), 3):
		var formed := true
		for j in 3:
			var k := indices[i + j]
			var p := points[k]
			formed = formed and p.z >= -2.041 and p.z <= 0.361 and \
				p.y > 0.17 and p.y < 0.38 and normals[k].y > 0.91
		if not formed:
			continue
		hood += 1
		for j in 3:
			var k := indices[i + j]
			var p := points[k]
			hood_low = minf(hood_low, p.y)
			if is_equal_approx(p.z, -1.43) and colors[k].r > 0.72:
				if absf(p.x) < 0.001 and p.y >= 0.306 and p.y <= 0.310:
					crown += 1
				if absf(p.x) >= 0.47 and absf(p.x) <= 0.49 and p.y >= 0.292 and p.y <= 0.300:
					shoulders[0 if p.x < 0.0 else 1] += 1
	if hood != 40 or hood_low < 0.177 or crown == 0 or shoulders.x == 0 or shoulders.y == 0:
		_fail("The pickup needs a quiet raised bonnet center and wide shoulders above the old wheel arches")
		return false
	for side: float in [-1.0, 1.0]:
		for edge: Vector3 in [Vector3(0.713 * side, 0.178, -2.04),
				Vector3(0.835 * side, 0.244, -1.86), Vector3(0.864 * side, 0.272, -0.73)]:
			if not Array(points).any(func(p: Vector3) -> bool: return p.distance_squared_to(edge) < 0.00000001):
				_fail("The pressed bonnet moved an original fender join")
				return false
	print("Pickup bonnet: pressed center and tapered shoulders on 40 existing triangles.")
	print("GSA_OTA_DEPOT_PICKUP_BONNET_PRESS_PASS")
	return true


func _verify_stamped_tailgate(mesh: ArrayMesh) -> bool:
	var data := mesh.surface_get_arrays(0)
	var points := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
	var tones := data[Mesh.ARRAY_COLOR] as PackedColorArray
	var skin := 0
	var returns := 0
	var pulls := 0
	for i in range(0, indices.size(), 3):
		var is_skin := true
		var is_pull := true
		var outer_z := -INF
		var inner_z := INF
		for j in 3:
			var p := points[indices[i + j]]
			is_skin = is_skin and absf(p.x) <= 0.584 and p.y >= 0.027 and p.y <= 0.209
			is_pull = is_pull and absf(p.x) <= 0.118 and p.y >= 0.129 and p.y <= 0.158
			outer_z = maxf(outer_z, p.z)
			inner_z = minf(inner_z, p.z)
		var normal := normals[indices[i]]
		if is_skin and is_equal_approx(inner_z, 2.018):
			if is_equal_approx(outer_z, 2.018) and normal.z > 0.99:
				for j in 3:
					var at := indices[i + j]
					var expected := Color("#b9a57c") if points[at].y > 0.1 else Color("#8e7550")
					if not _near_paint(tones[at], expected, 0.003) or tones[at].a != 1.0:
						_fail("The two recessed pickup tailgate faces must keep their warm enamel and muted lower edge.")
						return false
				skin += 1
			elif is_equal_approx(outer_z, 2.041) and maxf(absf(normal.x), absf(normal.y)) > 0.3:
				returns += 1
		if is_pull and is_equal_approx(inner_z, 2.025) and is_equal_approx(outer_z, 2.025):
			pulls += 1
	if skin != 2 or returns != 8 or pulls != 2:
		_fail("The pickup needs a recessed rear stamping with four returns and a short centered pull.")
		return false
	var envelope := AABB(Vector3(-0.949, -0.67, -2.058), Vector3(1.898, 1.54738, 4.116))
	if indices.size() != PICKUP_TRIANGLES * 3 or not mesh.get_aabb().is_equal_approx(envelope):
		_fail("The original pickup envelope must contain the mirror pair.")
		return false
	print("Depot pickup tailgate: 23 mm outer panel recess, 234 mm pull, unchanged full envelope.")
	print("GSA_OTA_DEPOT_PICKUP_STAMPED_TAILGATE_PASS")
	print("GSA_OTA_PICKUP_TAILGATE_ENAMEL_PASS 2")
	return true


func _near_paint(a: Color, b: Color, tolerance: float) -> bool:
	return maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) <= tolerance


func _verify_pressed_pickup_roof(mesh: ArrayMesh, collision: CollisionShape3D) -> bool:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var roof_points: Dictionary[Vector3, bool] = {}
	var roof_triangles := 0
	var seal_triangles := 0
	var cream_frames := 0
	var cream_roof := 0
	const SEAL := Color("#3c392d")
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if colors[a].is_equal_approx(SEAL) and colors[b].is_equal_approx(SEAL) and colors[c].is_equal_approx(SEAL):
			seal_triangles += 1
		var roof := minf(points[a].y, minf(points[b].y, points[c].y)) >= 0.80 and normals[a].y >= 0.95
		for vertex in [a, b, c]:
			var color := colors[vertex]
			# Surface arrays store vertex colours at 8-bit precision.
			var lift := inverse_lerp(Pickup.CAB_ENAMEL.r, 1.0, color.r)
			var roof_paint := roof and lift >= 0.012 and lift <= 0.167 and \
					_near_paint(color, Pickup.CAB_ENAMEL.lightened(lift), 2.0 / 255.0)
			var frame_paint := not roof and \
					(_near_paint(color, Pickup.CAB_ENAMEL.darkened(0.055), 1.01 / 255.0) or \
					_near_paint(color, Pickup.CAB_ENAMEL.lightened(0.055), 1.01 / 255.0))
			if roof_paint:
				cream_roof += 1
			elif frame_paint:
				var pt := points[vertex]
				if absf(pt.x) > 0.7651 or pt.y < 0.2519 or pt.z < -0.8701 or pt.z > 0.361 or \
						not arrays[Mesh.ARRAY_TEX_UV][vertex].is_equal_approx(Pickup.Glass.SOLID_UV):
					_fail("Cream finish escaped the painted window surrounds")
					return false
				cream_frames += 1
		if not roof:
			continue
		roof_triangles += 1
		for index in [a, b, c]:
			roof_points[points[index]] = true
	if roof_triangles != 32 or roof_points.size() != 25:
		_fail("Pickup needs a shaped cab crown on its existing draw surface")
		return false
	if cream_roof != 32 * 3 or cream_frames != 24 * 3:
		_fail("The cab finish should cover the existing roof and the 24 painted surround triangles")
		return false
	print("GSA_OTA_DEPOT_PICKUP_CAB_ENAMEL_PASS 32 roof and 24 surrounds")
	if seal_triangles != 32:
		_fail("The pickup's four rubber window surrounds must remain in the original cab batch")
		return false
	var roof_limit := collision.position.y + (collision.shape as BoxShape3D).size.y * 0.5
	if mesh.get_aabb().end.y > roof_limit:
		_fail("The pickup's roof must stay inside the original collision parcel")
		return false
	# Unmoved seams at the four glass corners, and the pressed centre
	# in between; these are cab-local positions, not camera-dependent.
	var marks := PackedVector3Array([
		Vector3(-0.628, 0.866, -0.465), Vector3(0.628, 0.866, -0.465),
		Vector3(-0.628, 0.833, 0.284), Vector3(0.628, 0.833, 0.284),
		Vector3(0.0, 0.87738, -0.36014), Vector3(0.0, 0.87451, -0.06803),
		Vector3(0.0, 0.85529, 0.18663)])
	for mark in marks:
		var found := false
		for point: Vector3 in roof_points:
			if point.distance_squared_to(mark) < 0.00000001:
				found = true
				break
		if not found:
			_fail("Pickup crown lost its shoulder or an original window join")
			return false
	print("Depot pickup roof: 26 mm centre pressing, 32 roof triangles; glass joins unchanged.")
	print("GSA_OTA_DEPOT_PICKUP_PRESSED_ROOF_PASS")
	print("GSA_OTA_DEPOT_PICKUP_WINDOW_SEALS_PASS")
	return true


func _verify_pickup_mirrors(pickup: StaticBody3D) -> bool:
	var bank := (pickup.get_node("ServicePickupBody").mesh as ArrayMesh).surface_get_arrays(0)
	var vertices: PackedVector3Array = bank[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = bank[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = bank[Mesh.ARRAY_INDEX]
	for side: float in [-1.0, 1.0]:
		var glass_faces := 0
		var cap_faces := 0
		var tip := 0.0
		var housing_faces := 0
		for i in range(0, indices.size(), 3):
			var belongs := true
			for j in 3:
				var v := vertices[indices[i + j]]
				belongs = belongs and v.x * side >= 0.788 and v.y >= 0.330 and v.y <= 0.455 \
					and v.z >= -0.773 and v.z <= -0.652
			if not belongs:
				continue
			housing_faces += 1
			var n := normals[indices[i]]
			var center_face := true
			for j in 3:
				var v := vertices[indices[i+j]]
				center_face = center_face and v.x*side > .795 and v.x*side < .925
			if center_face:
				glass_faces += int(n.z > 0.90)
				cap_faces += int(n.z < -0.90)
			for j in 3:
				tip = maxf(tip, vertices[indices[i + j]].x * side)
		print("MIRROR_FACE_COUNTS ",glass_faces," ",cap_faces," housing ",housing_faces)
		if glass_faces != 2 or cap_faces != 2 or housing_faces != 28 or not is_equal_approx(tip, 0.928) or tip > PARCEL.x * 0.5:
			_fail("Both distinct pickup mirrors must face back and stay inside the parked collider")
			return false
	print("GSA_OTA_DEPOT_PICKUP_MIRRORS_PASS")
	return true


func _verify_wagon() -> bool:
	var wagon := current_scene.get_node_or_null("DepotParkedWagon") as StaticBody3D
	if wagon == null or not wagon.position.is_equal_approx(WAGON_PARKING):
		_fail("The wagon must be parked in the fixed north depot curbside mark")
		return false
	var art := wagon.get_node_or_null("StationWagon") as MeshInstance3D
	var shapes := wagon.find_children("*", "CollisionShape3D", false, false)
	if art == null or shapes.size() != 1 or not (shapes[0].shape as BoxShape3D).size.is_equal_approx(WAGON_PARCEL):
		_fail("The wagon must be one static and correctly sized physical prop")
		return false
	var faces := art.mesh.get_faces()
	for side: float in [-1.0, 1.0]:
		var mirror_width := 0.0
		for v in faces:
			if v.y > 0.29 and v.y < 0.41 and v.z > -0.94 and v.z < -0.82:
				mirror_width = maxf(mirror_width, side * v.x)
		if not is_equal_approx(mirror_width, 0.938):
			_fail("The wagon needs two period door mirrors inside its existing footprint")
			return false
	var arrays := (art.mesh as ArrayMesh).surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var bands := PackedColorArray([Color("#c7bd9f"), Color("#ce884c"), Color("#ad4238")])
	var lower := PackedFloat32Array([-0.008, 0.036, 0.090])
	var upper := PackedFloat32Array([0.030, 0.084, 0.193])
	for side: float in [-1.0, 1.0]:
		for band in bands.size():
			var vertices: Dictionary[Vector3, bool] = {}
			for i in points.size():
				var v := points[i]
				if not is_equal_approx(v.z, 1.942) or side * v.x <= 0.52 or side * v.x >= 0.74:
					continue
				var expected := bands[band].darkened(0.16) if is_equal_approx(v.y, lower[band]) \
					else bands[band].lightened(0.13)
				if (is_equal_approx(v.y, lower[band]) or is_equal_approx(v.y, upper[band])) \
						and Vector3(colors[i].r, colors[i].g, colors[i].b).distance_to(Vector3(expected.r, expected.g, expected.b)) < 0.007:
					vertices[v] = true
			if vertices.size() != 4:
				_fail("Each upright wagon tail lamp needs three distinct shaded lens tiers")
				return false
	var roof_marks := PackedVector3Array([
		Vector3(0.0, 0.745, -0.33696), Vector3(0.0, 0.745, 1.33828),
		Vector3(-0.610, 0.717, -0.58), Vector3(0.610, 0.717, -0.58),
		Vector3(-0.610, 0.717, 1.59), Vector3(0.610, 0.717, 1.59)])
	for mark in roof_marks:
		var found := false
		for v in points:
			if v.distance_squared_to(mark) < 0.00000001:
				found = true
				break
		if not found:
			_fail("Wagon roof needs a pressed centre without moving its glass joins")
			return false
	if art.mesh.get_surface_count() != 1 or faces.size() != (844 + 28 + 4 + 8 + 64 + 4 + 16 + 28 + 24 + 8 + 24) * 3:
		_fail("The wagon must retain one surface: its shell, 28 carrier faces, twelve wiper faces, 64 extra wheel-sector faces four front-plate faces and sixteen additional mirror-cap faces and 28 additional fluted glass faces and 24 additional radiator rib faces and eight additional side strip faces")
		return false
	var roof_rear := -INF
	for v in faces:
		if v.y > 0.71:
			roof_rear = maxf(roof_rear, v.z)
	# The physical parking parcel is unchanged; recessed caps narrow only the visual mesh.
	var expected_visual := AABB(Vector3(-0.941, -0.67, -1.958), Vector3(1.882, 1.432, 3.916))
	if not is_equal_approx(roof_rear, 1.59) or not art.mesh.get_aabb().is_equal_approx(expected_visual):
		_fail("The original wagon’s cargo roof and footprint must remain distinct")
		return false
	var seal := Color("#514940").lerp(Color("#826f58"), 0.14)
	var seal_top := seal.lightened(0.047)
	var seals := Vector2i.ZERO
	for i in points.size():
		var col := colors[i]
		if Vector3(col.r, col.g, col.b).distance_to(Vector3(seal.r, seal.g, seal.b)) > 0.006 and \
				Vector3(col.r, col.g, col.b).distance_to(Vector3(seal_top.r, seal_top.g, seal_top.b)) > 0.006:
			continue
		var v := points[i]
		if absf(v.x) < 0.60 or v.z < 0.95 or v.z > 1.85 or v.y < 0.269 or v.y > 0.718:
			continue
		if v.x < 0.0:
			seals.x += 1
		else:
			seals.y += 1
	if seals != Vector2i(18, 18):
		_fail("The parked wagon needs matching rubber surrounds on its two fixed cargo panes: %s" % str(seals))
		return false
	print("GSA_OTA_PARKED_WAGON_CARGO_SEALS_PASS")
	print("GSA_OTA_PARKED_WAGON_MIRRORS_PASS")
	print("GSA_OTA_PARKED_WAGON_TAIL_STACKS_PASS")
	print("GSA_OTA_PARKED_WAGON_ROOF_SKIN_PASS")
	return true


func _sample_pickup_clearance(car: SurveyCar) -> void:
	if car.global_position.x < 15.5:
		return
	var left_x := INF
	var min_z := INF
	var max_z := -INF
	for x: float in [-0.865, 0.865]:
		for z: float in [-1.91, 1.91]:
			var corner := car.to_global(Vector3(x, 0, z))
			left_x = minf(left_x, corner.x)
			min_z = minf(min_z, corner.z)
			max_z = maxf(max_z, corner.z)
	if max_z >= PARKING.z - PARCEL.z * 0.5 and min_z <= PARKING.z + PARCEL.z * 0.5:
		_minimum_lane_gap = minf(_minimum_lane_gap, left_x - PARKING.x - PARCEL.x * 0.5)
	if max_z >= WAGON_PARKING.z - WAGON_PARCEL.z * 0.5 and min_z <= WAGON_PARKING.z + WAGON_PARCEL.z * 0.5:
		_minimum_wagon_gap = minf(_minimum_wagon_gap, left_x - WAGON_PARKING.x - WAGON_PARCEL.x * 0.5)


func _capture(label: String, minimum_width: float, center := PARKING) -> bool:
	var camera := root.get_camera_3d()
	if camera != current_scene.get_node("Camera"):
		_fail("Review replaced the real street camera")
		return false
	var low := Vector2.INF
	var high := -Vector2.INF
	for x: float in [-0.94, 0.94]:
		for y: float in [-0.67, 0.87]:
			for z: float in [-2.06, 2.06]:
				var corner := center + Vector3(x, y, z)
				if camera.is_position_behind(corner):
					_fail("Depot art is behind the ordinary %s camera" % label)
					return false
				var screen := camera.unproject_position(corner)
				low = low.min(screen)
				high = high.max(screen)
	var projected := Rect2(low, high - low)
	if projected.size.x < minimum_width * root.size.x or not root.get_visible_rect().grow(-8).encloses(projected):
		_fail("Unreadable parked vehicle in the ordinary %s camera: %s" % [label, projected])
		return false
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, center + Vector3.UP * 0.25)
	var first := camera.get_world_3d().direct_space_state.intersect_ray(ray)
	var prop := "DepotParkedWagon" if label == "wagon" else "DepotServicePickup"
	if not _stock and (first.is_empty() or first.collider.name != prop):
		_fail("Foreground geometry hides the parked vehicle from the %s camera" % label)
		return false
	if not _output.is_empty():
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		if shot == null or shot.is_empty() or shot.save_png(_output.path_join("wagon-walk.png" if label == "wagon" else "pickup-%s.png" % label)) != OK:
			_fail("Could not capture the ordinary %s camera" % label)
			return false
	print("Depot %s camera %s projected %s" % [label, camera.global_transform, projected])
	return true


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame

func _verify_unlit_pickup_lenses(mesh: ArrayMesh) -> bool:
	var surface := mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = surface[Mesh.ARRAY_COLOR]
	var caps := Vector2i.ZERO
	var bases := Vector2i.ZERO
	for index in indices:
		var point := vertices[index]
		if not is_equal_approx(point.z, -2.048) or absf(point.x) < 0.4139 or absf(point.x) > 0.6351:
			continue
		var side := 0 if point.x < 0.0 else 1
		if is_equal_approx(point.y, 0.014) and absf(colors[index].r - Color("#969386").r) < 0.005:
			bases[side] += 1
		elif is_equal_approx(point.y, 0.124) and absf(colors[index].r - Color("#c8bea4").r) < 0.005:
			caps[side] += 1
		else:
			_fail("Pickup lamp corners must stay on the original shaded lens face")
			return false
	if bases != Vector2i(3, 3) or caps != Vector2i(3, 3):
		_fail("Both pickup lenses need the original two faces and a distinct lower shade")
		return false
	print("GSA_OTA_PICKUP_UNLIT_LENSES_PASS")
	return true


func _verify_pickup_lamp_seals(mesh: ArrayMesh) -> bool:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var counts := [Vector4i.ZERO, Vector4i.ZERO]
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		if not is_equal_approx(a.z, -2.046) or not is_equal_approx(b.z, a.z) or not is_equal_approx(c.z, a.z):
			continue
		var extent_x := Vector2(minf(absf(a.x), minf(absf(b.x), absf(c.x))),
			maxf(absf(a.x), maxf(absf(b.x), absf(c.x))))
		var extent_y := Vector2(minf(a.y, minf(b.y, c.y)), maxf(a.y, maxf(b.y, c.y)))
		if extent_x.x < 0.3819 or extent_x.y > 0.6501 or extent_y.x < -0.0131 or extent_y.y > 0.1521:
			continue
		var strip := -1
		if extent_y.y <= 0.0141:
			strip = 0
		elif extent_y.x >= 0.1239:
			strip = 1
		elif extent_x.y <= 0.4141:
			strip = 2
		elif extent_x.x >= 0.6349:
			strip = 3
		if strip < 0 or normals[indices[i]].dot(Vector3.FORWARD) < 0.99:
			_fail("Pickup seal must frame, not cover, either unlit lens")
			return false
		var side := 0 if a.x < 0.0 else 1
		var found: Vector4i = counts[side]
		found[strip] += 1
		counts[side] = found
	if counts != [Vector4i(2, 2, 2, 2), Vector4i(2, 2, 2, 2)]:
		_fail("Both pickup sealed beams need four matched gasket strips")
		return false
	print("GSA_OTA_PICKUP_LAMP_SEALS_PASS")
	return true
