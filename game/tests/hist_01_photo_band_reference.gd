extends SceneTree

const Support = preload("res://campaign/hist_01_photo_support.gd")
const Optical := preload("res://science/camera_kernel.gd")
const Raw := preload("res://campaign/hist_01_raw_image.gd")

func _initialize() -> void:
	if not _verify_pinhole_pixels():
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
		for point: Vector3 in points:
			if var_to_bytes(g._pixel(point,lens)) != var_to_bytes(_stock_pixel(point,lens)):
				push_error("Changed projected pixel %s %s" % [point,lens])
				return false
			comparisons+=1
	print("GSA_OTA_SCOUT_PINHOLE_EXACT_PASS ",comparisons)
	return true
