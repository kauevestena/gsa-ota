extends SceneTree

const Support = preload("res://campaign/hist_01_photo_support.gd")
const Optical := preload("res://science/camera_kernel.gd")
const Raw := preload("res://campaign/hist_01_raw_image.gd")

func _initialize() -> void:
	if not _verify_pinhole_pixels() or not _verify_grouped_cells():
		quit(1)
		return
	var chosen := Support.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 490819
	for i in range(180):
		var origin := Vector3(rng.randf_range(-160,160),rng.randf_range(-4,15),rng.randf_range(-22,5))
		var size := Vector3(rng.randf_range(0.001,24), rng.randf_range(0.001,7), rng.randf_range(0.001,11))
		chosen.add_rendered_box(AABB(origin,size), "s%d" % (i%5),str(i), "f%d" % (i%5))
	for i in range(12000):
		var a := Vector3(rng.randf_range(-175,175), rng.randf_range(-7,28), rng.randf_range(-19,27))
		var b := Vector3(a.x+rng.randf_range(-31,31), rng.randf_range(-7,28), rng.randf_range(-19,27))
		if i % 7 == 0:
			a.x = float(i % 37 - 18) * 10.0 - 9.0
			b.x = a.x + 17.5
		if i % 3 == 0:
			a.x = roundf(a.x)
		var id := ("%s%d" % ["s" if i % 2 == 0 else "f",i%5])
		if chosen.first_blocker(a,b,id,i%2 != 0) != _reference(chosen,a,b,id,i%2 != 0):
			push_error("Changed first blocking surface at ray %d" % i)
			quit(1)
			return
	# The API can still accept more scene geometry, even after a band exists.
	chosen.first_blocker(Vector3(80,100,100), Vector3(81,100,100), "none")
	chosen.add_rendered_box(AABB(Vector3(80,99,99),Vector3(2,2,2)), "extra","late_box")
	if chosen.first_blocker(Vector3(80,100,100), Vector3(81,100,100), "none") != "late_box":
		push_error("Adding a scene box did not invalidate the index")
		quit(1)
		return
	# Equal bounds still honor authored order and each renderer owner.
	# Both a cached narrow band and the broad fallback must agree.
	var tied := Support.new()
	var near := AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	tied.add_rendered_box(near, "skip", "first-semantic", "face-first")
	tied.add_rendered_box(near, "keep", "second", "face-first")
	tied.add_rendered_box(near, "keep", "third", "face-third")
	for span in [3.0, 70.0]:
		var left := Vector3(-span, 0, 0)
		var right := Vector3(span, 0, 0)
		if tied.first_blocker(left, right, "skip") != "second" \
				or tied.first_blocker(left, right, "face-first", true) != "third" \
				or tied.first_blocker(left, right, "none", true) != "first-semantic":
			push_error("Optimized candidates changed authored order or owner exemption")
			quit(1)
			return
	print("GSA_OTA_SCOUT_BLOCKER_ORDER_PASS")
	print("GSA_OTA_SCOUT_BAND_REFERENCE_PASS 12000")
	quit()


func _reference(s: Support, a: Vector3, b: Vector3, id: String, semantic: bool) -> String:
	var bounds := AABB(a, Vector3.ZERO).expand(b).grow(0.001)
	for box: Dictionary in s._boxes:
		if box["semantic_owner" if semantic else "owner"] == id or not box.bounds.intersects(bounds):
			continue
		if box.bounds.intersects_segment(a,b) != null:
			return box.name
	return ""


func _stock_pixel(local_camera: Vector3, k: Dictionary) -> Vector2:
	if -local_camera.z > 100.0:
		return Vector2(-1, -1)
	var projected := Optical._project_known_intrinsics(k, local_camera.x,-local_camera.y,-local_camera.z)
	return Vector2(projected.pixel[0], projected.pixel[1]) if projected.has("pixel") else Vector2(-1,-1)

func _verify_pinhole_pixels() -> bool:
	var g := Support.new()
	var rng := RandomNumberGenerator.new()
	rng.seed=371945
	var comparisons := 0
	for lens: Dictionary in [Raw.optics(),{"width":1280,"height":720,"fx":343.0,"fy":672.0,"cx":337.5,"cy":169.6},
			{"width":640,"height":360,"fx":201.0,"fy":270.5,"cx":330.0,"cy":180.0,"k1":0.12,"k2":-0.017}]:
		var points: Array[Vector3]=[Vector3(0,0,-100),Vector3(0,0,-100.00001),
			Vector3(0,0,0),Vector3(0,0,0.00001),Vector3(0,0,-0.00001),
			Vector3(INF,0,-3),Vector3(0,NAN,-3),Vector3(0,0,-INF)]
		for i in 4000:
			var depth := rng.randf_range(-1.5,101)
			points.append(Vector3(rng.randf_range(-160,160),rng.randf_range(-120,120),-depth))
			var x: float = -lens.cx/lens.fx if i % 2 == 0 else (lens.width-lens.cx)/lens.fx
			points.append(Vector3(x*depth*(1+rng.randf_range(-0.000001,0.000001)),0,-depth))
		var pinhole := g._pinhole_coefficients(lens)
		for point: Vector3 in points:
			var original := var_to_bytes(_stock_pixel(point,lens))
			if var_to_bytes(g._pixel(point,lens)) != original or var_to_bytes(g._review_pixel(point,lens,pinhole)) != original:
				push_error("Changed projected pixel %s %s" % [point,lens])
				return false
			comparisons+=1
	print("GSA_OTA_SCOUT_PINHOLE_EXACT_PASS ",comparisons)
	return true

# Compare the retained stock per-ray path on ordinary and large coordinates,
# a shifted principal point, a radial lens and overlapping props.
func _verify_grouped_cells() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 861540
	var count := 0
	var kept := 0
	for scenario in 8:
		var scene := Support.new()
		var x0 := float(scenario % 4) * 100000.0
		for i in 20:
			var id := "f%02d" % i
			var wall := AABB(Vector3(x0 + i * 10.0 - 4.1, -0.15, -0.50), Vector3(8.20, 4.9, 0.31))
			scene.add_rendered_wall(id, wall, 0.06)
			scene.add_rendered_box(wall, id, "wall", "group")
		for i in 160:
			var at := Vector3(x0 + rng.randf_range(-6.2, 205.0), rng.randf_range(0.0, 2.2), rng.randf_range(-1.0, 26.0))
			var size := Vector3(rng.randf_range(0.001, 3.0), rng.randf_range(0.02, 2.8), rng.randf_range(0.005, 3.3))
			scene.add_rendered_box(AABB(at, size), "f%02d" % (i % 20), "prop%d" % i)
		for i in 36:
			var at := Vector3(x0 + rng.randf_range(-10, 206), rng.randf_range(0.4, 6.0), rng.randf_range(-1.3, 24.0))
			var basis := Basis.looking_at(Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(-0.3, 0.3), -1.0))
			var optic := Transform3D(basis, at)
			var k := Raw.optics()
			if i % 3 == 1:
				k.k1 = 0.11
				k.k2 = -0.025
			if i % 3 == 2:
				k.cx += 90.0
			var receipt := scene.receipt("test", optic, k)
			var expected := _cell_per_ray_reference(scene, optic, k)
			if var_to_bytes([receipt.candidate_cell_ids, receipt.projected_min_side_px]) != var_to_bytes(expected):
				push_error("Grouped occlusion changed ordered cell IDs or a projected width: %d/%d" % [scenario, i])
				return false
			if var_to_bytes(scene.visible_facades(optic,k)) != var_to_bytes(_facade_per_ray_reference(scene,optic,k)):
				push_error("Grouped semantic facade visibility changed ordered results: %d/%d" % [scenario,i])
				return false
			kept += receipt.candidate_cell_ids.size()
			count += 1
	if kept < 300:
		push_error("Too few complete cells to exercise the grouped and original paths")
		return false
	print("GSA_OTA_SCOUT_CELL_OCCLUSION_EXACT_PASS ", count)
	print("GSA_OTA_SCOUT_FACADE_VISIBILITY_EXACT_PASS ", count)
	return true


func _cell_per_ray_reference(scene: Support, optic: Transform3D, k: Dictionary) -> Array:
	var hits: Array[String] = []
	var widths := {}
	var inverse := optic.affine_inverse()
	for face: Dictionary in scene._faces:
		var south: float = face.south_z
		if optic.origin.z <= south:
			continue
		for i in Support.COLS:
			var x: float = face.west + i * Support.CELL_M
			var y: float = face.base_y
			var center := Vector3(x + Support.CELL_M * 0.5, y + Support.CELL_M * 0.5, south)
			if _stock_pixel(inverse * center, k).x < 0.0:
				continue
			var open := scene.first_blocker(optic.origin, center, face.id).is_empty()
			var low := Vector2(INF, INF)
			var high := Vector2(-INF, -INF)
			for side: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var corner := Vector3(x + side.x * Support.CELL_M, y + side.y * Support.CELL_M, south)
				var pixel := _stock_pixel(inverse * corner, k)
				if not open or pixel.x < 0.0 or not scene.first_blocker(optic.origin, center.lerp(corner, 0.9), face.id).is_empty():
					open = false
					break
				low = low.min(pixel)
				high = high.max(pixel)
			if open:
				var id := "%s/%s/%d" % [Support.PROFILE, face.id, i]
				hits.append(id)
				var span := high - low
				widths[id] = minf(span.x, span.y)
	return [hits, widths]



# The original five independent, ordered rays, with the semantic owner
# exception (not the physical owner). Preserve exact center projection and counts.
func _facade_per_ray_reference(scene: Support, optic: Transform3D, k: Dictionary) -> Array[Dictionary]:
	var visible: Array[Dictionary] = []
	if not Optical._valid_intrinsics(k):
		return visible
	var inverse := optic.affine_inverse()
	for face: Dictionary in scene._faces:
		var wall: AABB = face.wall
		var mid := wall.get_center()
		mid.z = wall.end.z
		if optic.origin.z <= mid.z:
			continue
		var center_px := _stock_pixel(inverse * mid,k)
		if center_px.x < 0.0:
			continue
		var delta := wall.size * 0.325
		var clear := 0
		for offset: Vector3 in [Vector3.ZERO,Vector3(-delta.x,-delta.y,0),
				Vector3(-delta.x,delta.y,0),Vector3(delta.x,-delta.y,0),Vector3(delta.x,delta.y,0)]:
			var target := mid + offset
			if _stock_pixel(inverse * target,k).x >= 0.0 and _reference(scene,optic.origin,target,face.id,true).is_empty():
				clear += 1
		if clear >= Support.MIN_CLEAR_FACADE_RAYS:
			visible.append({"id":face.id,"center_px":center_px,"clear_rays":clear})
	return visible
