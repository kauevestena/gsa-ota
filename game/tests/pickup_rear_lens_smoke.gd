extends "res://tests/pickup_bed_rail_smoke.gd"
## The rear lenses are visible from two ordinary eastbound chase views.

var _lens_before: ArrayMesh

class StockLens extends "res://street/street_service_pickup.gd":
	func _pickup_rear_lenses(side: float) -> void:
		_flat_panel(side * 0.627, side * 0.776, -0.036, 0.120, 2.046, Color("#a44f3d"), Vector3.BACK)
		_flat_panel(side * 0.644, side * 0.777, 0.096, 0.147, 2.049, Color("#bb7c49"), Vector3.BACK)


func _run() -> void:
	Pickup._pickup_samples = []
	var stock := StockLens.new().make_pickup()
	_lens_before = stock.get_node("ServicePickupBody").mesh
	stock.free()
	Pickup._pickup_samples = []
	await super()


func _before_review_leaves_street() -> void:
	_lens_before = null
	await super()


func _capture(label: String, minimum_width: float, center := PARKING) -> bool:
	if not await super(label, minimum_width, center):
		return false
	if label != "chase":
		return true
	var body := current_scene.get_node("DepotServicePickup") as StaticBody3D
	var shell := body.get_node("ServicePickupBody") as MeshInstance3D
	if not _lens_scope(shell.mesh):
		_fail("Rear lens pigmentation changed outside its original quads.")
		return false
	if not _lens_view(body, shell, "far"):
		return false
	var car := current_scene.get_node("SurveyCar") as SurveyCar
	if not await _drive_toward(car, Vector2(19.03, 12.46)):
		_fail("Cannot reach the closer rear view with ordinary controls.")
		return false
	if not _lens_view(body, shell, "near"):
		return false
	print("GSA_OTA_PICKUP_LENS_FRAMING_PASS 2" if DisplayServer.get_name() == "headless" else "GSA_OTA_PICKUP_LENS_NATIVE_PASS 2")
	return true


func _lens_scope(present: ArrayMesh) -> bool:
	if present.get_surface_count() != 1 or _lens_before.get_aabb() != present.get_aabb() \
			or _lens_before.get_faces() != present.get_faces():
		return false
	var a := _lens_before.surface_get_arrays(0)
	var b := present.surface_get_arrays(0)
	var ai: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var bi: PackedInt32Array = b[Mesh.ARRAY_INDEX]
	if ai.size() != bi.size():
		return false
	var counts := [0, 0, 0, 0]
	for i in ai.size():
		for attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
			if a[attr][ai[i]] != b[attr][bi[i]]:
				return false
		if a[Mesh.ARRAY_COLOR][ai[i]] == b[Mesh.ARRAY_COLOR][bi[i]]:
			continue
		var point: Vector3 = b[Mesh.ARRAY_VERTEX][bi[i]]
		var amber := is_equal_approx(point.z, 2.049)
		var red := is_equal_approx(point.z, 2.046)
		var x := absf(point.x)
		var inside := amber and x >= 0.643 and x <= 0.778 and point.y >= 0.095 and point.y <= 0.148
		inside = inside or (red and x >= 0.626 and x <= 0.777 and point.y >= -0.037 and point.y <= 0.121)
		if not inside:
			return false
		counts[int(amber) * 2 + int(point.x > 0)] += 1
	print("GSA_OTA_PICKUP_LENS_SCOPE ", counts)
	return counts == [6, 6, 6, 6]


func _lens_view(body: StaticBody3D, shell: MeshInstance3D, label: String) -> bool:
	var camera := root.get_camera_3d()
	var local := body.to_local(camera.global_position)
	if local.z < 6.0 or local.z > 11.0:
		_fail("Expected a rear view at ordinary chase-camera distance.")
		return false
	var bounds: Array[Rect2i] = []
	for side: float in [-1.0, 1.0]:
		var rect := Rect2()
		for x: float in [0.627, 0.777]:
			for y: float in [-0.036, 0.147]:
				var p := body.to_global(Vector3(x * side, y, 2.049))
				if camera.is_position_behind(p):
					_fail("The rear cluster left the chase view.")
					return false
				var px := camera.unproject_position(p)
				rect = Rect2(px, Vector2.ONE) if rect == Rect2() else rect.expand(px)
		if rect.size.x < 8.0 or rect.size.y < 9.0 or not Rect2(Vector2.ZERO, Vector2(VIEW)).grow(-8).encloses(rect):
			_fail("Expected a meaningful rear lamp crop.")
			return false
		bounds.append(Rect2i(rect.grow(3.0)))
	if DisplayServer.get_name() == "headless":
		return true
	var loop := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = false
	var present := shell.mesh
	shell.mesh = _lens_before
	var old := _raster()
	shell.mesh = present
	var new := _raster()
	shell.mesh = _lens_before
	var repeat := _raster()
	shell.mesh = present
	RenderingServer.render_loop_enabled = loop
	if old == null or new == null or repeat == null or old.get_size() != VIEW \
			or new.get_size() != VIEW or old.get_format() != new.get_format() \
			or old.get_data() != repeat.get_data():
		_fail("Rear lens renders must be a stable matched pair.")
		return false
	var a := old.get_data()
	var b := new.get_data()
	var channels := 4 if old.get_format() == Image.FORMAT_RGBA8 else 3
	var changed := 0
	var outside := 0
	var peak := 0
	if a.size() != VIEW.x * VIEW.y * channels or b.size() != a.size():
		_fail("Unexpected review image layout.")
		return false
	for i in VIEW.x * VIEW.y:
		var at := i * channels
		var delta := maxi(absi(a[at]-b[at]), maxi(absi(a[at+1]-b[at+1]), absi(a[at+2]-b[at+2])))
		if delta == 0:
			continue
		var pt := Vector2i(i % VIEW.x, i / VIEW.x)
		if bounds[0].has_point(pt) or bounds[1].has_point(pt):
			changed += 1
			peak = maxi(peak, delta)
		else:
			outside += 1
	print("GSA_OTA_PICKUP_LENS_RASTER ", JSON.stringify([label,changed,outside,peak]))
	if changed < 12 or outside != 0 or peak < 6:
		_fail("The shaded lens must be visibly scoped in the chase view.")
		return false
	return _output.is_empty() or (old.save_png(_output.path_join("pickup-lens-" + label + "-before.png")) == OK \
		and new.save_png(_output.path_join("pickup-lens-" + label + "-after.png")) == OK)
