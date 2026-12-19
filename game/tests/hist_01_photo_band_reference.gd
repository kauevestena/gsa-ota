extends SceneTree

const Support = preload("res://campaign/hist_01_photo_support.gd")

func _initialize() -> void:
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
