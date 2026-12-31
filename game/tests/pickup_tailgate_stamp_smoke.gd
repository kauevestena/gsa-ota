extends "res://tests/pickup_bed_rail_smoke.gd"
## The tailgate is visible from two ordinary eastbound chase views.

var _stamp_before: ArrayMesh

class StockStamp extends "res://street/street_service_pickup.gd":
	func _pickup_tailgate() -> void:
		# A shallow stamping in the shut outer skin, not in the open cargo bed.
		# Frame endpoints join the old body; recess and pull stop behind them.
		var frame := PackedVector3Array([
			Vector3(-0.817, -0.189, 2.041), Vector3(0.817, -0.189, 2.041),
			Vector3(0.817, 0.223, 2.041), Vector3(-0.817, 0.223, 2.041)])
		var shoulder := PackedVector3Array([
			Vector3(-0.583, 0.028, 2.041), Vector3(0.583, 0.028, 2.041),
			Vector3(0.583, 0.208, 2.041), Vector3(-0.583, 0.208, 2.041)])
		var inset := PackedVector3Array([
			Vector3(-0.523, 0.053, 2.018), Vector3(0.523, 0.053, 2.018),
			Vector3(0.523, 0.179, 2.018), Vector3(-0.523, 0.179, 2.018)])
		var tone := OCHRE.darkened(0.10)
		var returns := PackedColorArray([tone.lightened(0.015), tone.darkened(0.055),
			tone.darkened(0.115), tone.darkened(0.055)])
		for edge in 4:
			var next := (edge + 1) % 4
			_quad(frame[edge], frame[next], shoulder[next], shoulder[edge], tone, Vector3.BACK)
			_quad(shoulder[edge], shoulder[next], inset[next], inset[edge], returns[edge], Vector3.BACK)
		# Warm enamel inset on the stamped steel. The underside of the panel
		# keeps more of the original ochre as it rolls toward the step.
		var lower_enamel := Color("#8e7550")
		var upper_enamel := Color("#b9a57c")
		_tinted_quad([inset[0], inset[1], inset[2], inset[3]],
			PackedColorArray([lower_enamel, lower_enamel, upper_enamel, upper_enamel]), Vector3.BACK)
		_flat_panel(-0.117, 0.117, 0.130, 0.157, 2.025, SILL.darkened(0.24), Vector3.BACK)

func _run() -> void:
	Pickup._pickup_samples = []
	var stock := StockStamp.new().make_pickup()
	_stamp_before = stock.get_node("ServicePickupBody").mesh
	stock.free()
	Pickup._pickup_samples = []
	await super()


func _before_review_leaves_street() -> void:
	_stamp_before = null
	await super()


func _capture(label: String, minimum_width: float, center := PARKING) -> bool:
	var destination := _output
	_output = ""
	var inherited := await super(label, minimum_width, center)
	_output = destination
	if not inherited:
		return false
	if label != "chase":
		return true
	var body := current_scene.get_node("DepotServicePickup") as StaticBody3D
	var shell := body.get_node("ServicePickupBody") as MeshInstance3D
	if not _stamp_scope(shell.mesh):
		_fail("Tailgate finish changed outside the four outer faces or centered pull.")
		return false
	if not _stamp_view(body, shell, "far"):
		return false
	var car := current_scene.get_node("SurveyCar") as SurveyCar
	if not await _drive_toward(car, Vector2(19.03, 12.46)):
		_fail("Cannot reach the closer rear view with ordinary controls.")
		return false
	if not _stamp_view(body, shell, "near"):
		return false
	print("GSA_OTA_PICKUP_STAMP_FRAMING_PASS 2" if DisplayServer.get_name() == "headless" else "GSA_OTA_PICKUP_STAMP_NATIVE_PASS 2")
	return true


func _stamp_scope(present: ArrayMesh) -> bool:
	if present.get_surface_count() != 1 or _stamp_before.get_aabb() != present.get_aabb() \
			or _stamp_before.get_faces() != present.get_faces():
		return false
	var a := _stamp_before.surface_get_arrays(0)
	var b := present.surface_get_arrays(0)
	var ai: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var bi: PackedInt32Array = b[Mesh.ARRAY_INDEX]
	if ai.size() != bi.size():
		return false
	var counts := [0, 0]
	for i in ai.size():
		for attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
			if a[attr][ai[i]] != b[attr][bi[i]]:
				return false
		if a[Mesh.ARRAY_COLOR][ai[i]] == b[Mesh.ARRAY_COLOR][bi[i]]:
			continue
		var point: Vector3 = b[Mesh.ARRAY_VERTEX][bi[i]]
		var x := absf(point.x)
		var tone: Color
		if is_equal_approx(point.z, 2.025) and is_equal_approx(x, 0.117) and (is_equal_approx(point.y, .130) or is_equal_approx(point.y, .157)):
			counts[1] += 1
			tone = Color("#49453b") if point.y < .14 else Color("#97917b")
		elif is_equal_approx(point.z, 2.041) and is_equal_approx(x, .817) and (is_equal_approx(point.y, -.189) or is_equal_approx(point.y, .223)):
			counts[0] += 1
			tone = Color("#846d48") if point.y < 0 else Color("#b19a6b")
		elif is_equal_approx(point.z, 2.041) and is_equal_approx(x, .583) and (is_equal_approx(point.y, .028) or is_equal_approx(point.y, .208)):
			counts[0] += 1
			tone = Color("#786344") if point.y < .1 else Color("#a28b60")
		else:
			return false
		if not _near_paint(b[Mesh.ARRAY_COLOR][bi[i]], tone, .003) or b[Mesh.ARRAY_COLOR][bi[i]].a != a[Mesh.ARRAY_COLOR][ai[i]].a:
			return false
	if counts != [24, 6]:return false
	print("GSA_OTA_PICKUP_STAMP_SCOPE_PASS 8 2")
	return true


func _stamp_view(body: StaticBody3D, shell: MeshInstance3D, label: String) -> bool:
	var camera := root.get_camera_3d()
	var local := body.to_local(camera.global_position)
	if local.z < 6.0 or local.z > 11.0:
		_fail("Expected a rear view at ordinary chase-camera distance.")
		return false
	var rect := Rect2()
	for x: float in [-0.817, 0.817]:
		for y: float in [-0.189, 0.223]:
			var p := body.to_global(Vector3(x, y, 2.041))
			if camera.is_position_behind(p):
				_fail("Tailgate left the chase view.")
				return false
			var px := camera.unproject_position(p)
			rect = Rect2(px, Vector2.ONE) if rect == Rect2() else rect.expand(px)
	if rect.size.x < 35.0 or rect.size.y < 12.0 or not Rect2(Vector2.ZERO, Vector2(VIEW)).grow(-8).encloses(rect):
		_fail("Expected a meaningful tailgate crop.")
		return false
	var bounds := Rect2i(rect.grow(3.0))
	print("PICKUP_STAMP_FRAMING ", JSON.stringify([label,local.length(),rect.size.x,rect.size.y]))
	if DisplayServer.get_name() == "headless":
		return true
	var loop := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = false
	var present := shell.mesh
	shell.mesh = _stamp_before
	var old := _raster()
	shell.mesh = present
	var new := _raster()
	shell.mesh = _stamp_before
	var repeat := _raster()
	shell.mesh = present
	RenderingServer.render_loop_enabled = loop
	if old == null or new == null or repeat == null or old.get_size() != VIEW \
			or new.get_size() != VIEW or old.get_format() != new.get_format() \
			or old.get_data() != repeat.get_data():
		_fail("Tailgate renders must be a stable matched pair.")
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
		if bounds.has_point(pt):
			changed += 1
			peak = maxi(peak, delta)
		else:
			outside += 1
	print("GSA_OTA_PICKUP_STAMP_RASTER ", JSON.stringify([label,changed,outside,peak]))
	if changed < 30 or outside != 0 or peak < 8:
		_fail("The shaded stamped sheet must be visibly scoped in the chase view.")
		return false
	return _output.is_empty() or (old.save_png(_output.path_join("pickup-stamp-" + label + "-before.png")) == OK \
		and new.save_png(_output.path_join("pickup-stamp-" + label + "-after.png")) == OK)
