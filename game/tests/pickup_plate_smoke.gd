extends "res://tests/pickup_bed_rail_smoke.gd"
## Fictional depot plate marks in two ordinary eastbound chase views.

var _plate_before: ArrayMesh

class StockPlate extends "res://street/street_service_pickup.gd":
	func _pickup_plate_marks() -> void:
		pass


func _run() -> void:
	Pickup._pickup_samples = []
	var stock := StockPlate.new().make_pickup()
	_plate_before = stock.get_node("ServicePickupBody").mesh
	stock.free()
	Pickup._pickup_samples = []
	await super()


func _before_review_leaves_street() -> void:
	_plate_before = null
	await super()


func _capture(label: String, minimum_width: float, center := PARKING) -> bool:
	if not await super(label, minimum_width, center):
		return false
	if label != "chase":
		return true
	var body := current_scene.get_node("DepotServicePickup") as StaticBody3D
	var shell := body.get_node("ServicePickupBody") as MeshInstance3D
	if not _plate_scope(shell.mesh):
		_fail("Plate marks modified the original pickup geometry.")
		return false
	if not _plate_view(body, shell, "far"):
		return false
	var car := current_scene.get_node("SurveyCar") as SurveyCar
	if not await _drive_toward(car, Vector2(19.03, 12.46)):
		_fail("Cannot reach the closer rear view with ordinary controls.")
		return false
	if not _plate_view(body, shell, "near"):
		return false
	print("GSA_OTA_PICKUP_PLATE_FRAMING_PASS 2" if DisplayServer.get_name() == "headless" else "GSA_OTA_PICKUP_PLATE_NATIVE_PASS 2")
	return true


func _plate_scope(present: ArrayMesh) -> bool:
	if present.get_surface_count()!=1 or _plate_before.get_aabb()!=present.get_aabb():
		return false
	var a:=_plate_before.surface_get_arrays(0)
	var b:=present.surface_get_arrays(0)
	var ai:PackedInt32Array=a[Mesh.ARRAY_INDEX]
	var bi:PackedInt32Array=b[Mesh.ARRAY_INDEX]
	if ai.size()!=964*3 or bi.size()!=1018*3:
		return false
	for i in ai.size():
		for attr in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV]:
			if a[attr][ai[i]]!=b[attr][bi[i]]:
				return false
	for i in range(ai.size(),bi.size()):
		var p:Vector3=b[Mesh.ARRAY_VERTEX][bi[i]]
		var n:Vector3=b[Mesh.ARRAY_NORMAL][bi[i]]
		if absf(p.x)>.1251 or p.y<-.0461 or p.y>.0231 or absf(p.z-2.050)>.0001 or n.dot(Vector3.BACK)<.90:
			return false
	print("GSA_OTA_PICKUP_PLATE_SCOPE_PASS 964 1018")
	return true


func _plate_view(body: StaticBody3D, shell: MeshInstance3D, label: String) -> bool:
	var camera := root.get_camera_3d()
	var local := body.to_local(camera.global_position)
	if local.z < 6.0 or local.z > 11.0:
		_fail("Expected a rear view at ordinary chase-camera distance.")
		return false
	var rect := Rect2()
	for x:float in [-.141,.141]:
		for y:float in [-.046,.023]:
			var p:=body.to_global(Vector3(x,y,2.050))
			if camera.is_position_behind(p):
				_fail("The plate left the chase view.")
				return false
			var px:=camera.unproject_position(p)
			rect=Rect2(px,Vector2.ONE) if rect==Rect2() else rect.expand(px)
	if rect.size.x<10.0 or rect.size.y<3.0 or not Rect2(Vector2.ZERO,Vector2(VIEW)).grow(-8).encloses(rect):
		_fail("Expected readable plate framing.")
		return false
	var bounds:=Rect2i(rect.grow(3.0))
	print("GSA_OTA_PICKUP_PLATE_VIEW ",label," ",rect)
	if DisplayServer.get_name() == "headless":
		return true
	var loop := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = false
	var present := shell.mesh
	shell.mesh = _plate_before
	var old := _raster()
	shell.mesh = present
	var new := _raster()
	shell.mesh = _plate_before
	var repeat := _raster()
	shell.mesh = present
	RenderingServer.render_loop_enabled = loop
	if old == null or new == null or repeat == null or old.get_size() != VIEW \
			or new.get_size() != VIEW or old.get_format() != new.get_format() \
			or old.get_data() != repeat.get_data():
		_fail("Plate renders must be a stable matched pair.")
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
	print("GSA_OTA_PICKUP_PLATE_RASTER ", JSON.stringify([label,changed,outside,peak]))
	if changed < 5 or outside != 0 or peak < 6:
		_fail("The plate marks must be visibly scoped in the chase view.")
		return false
	return _output.is_empty() or (old.save_png(_output.path_join("pickup-plate-" + label + "-before.png")) == OK \
		and new.save_png(_output.path_join("pickup-plate-" + label + "-after.png")) == OK)
