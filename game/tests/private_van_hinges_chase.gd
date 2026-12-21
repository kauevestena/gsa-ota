extends "res://tests/drive_loop_smoke.gd"
const Van = preload("res://street/street_depot_panelvan.gd")
const VIEW := Vector2i(960, 540)


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var car: SurveyCar = current_scene.get_node("SurveyCar")
	var van: StaticBody3D = current_scene.get_node("DepotPanelVan")
	var body: MeshInstance3D = van.get_node("PanelVanBody")
	var candidate: ArrayMesh = body.mesh
	Van._private_hinges_enabled = false
	Van._van_samples.clear()
	var stock_copy := Van.new().make_van()
	var stock: ArrayMesh = stock_copy.get_node("PanelVanBody").mesh
	stock_copy.free()
	Van._private_hinges_enabled = true
	RenderingServer.render_loop_enabled = false
	_key(KEY_E, true)
	for i in 4:
		await physics_frame
	_key(KEY_E, false)
	if not await BoardingWait.until_seated(self, car):
		return _fail("Normal E boarding failed")
	for target: Vector2 in ROUTE.slice(0, 7):
		if not await _drive_toward(car, target):
			return _fail("Could not drive to the east lane")
	for z: float in [-16.0, -13.65, -11.2]:
		RenderingServer.render_loop_enabled = false
		if not await _drive_toward(car, Vector2(19.0, z)):
			return _fail("Could not read the rear approach")
		_key(KEY_W, false)
		_key(KEY_A, false)
		_key(KEY_D, false)
		_key(KEY_SPACE, true)
		for i in 18:
			await physics_frame
		_key(KEY_SPACE, false)
		var camera := root.get_camera_3d()
		var zones := _zones(van, camera)
		print("GSA_PRIVATE_VAN_HINGE_CHASE ", JSON.stringify([z, str(car.position), str(camera.position),
			str(van.to_local(camera.position)), zones.map(func(x: Rect2i) -> String: return str(x))]))
		if z == -16.0:
			continue
		if camera == null or van.to_local(camera.position).z < 2.0 or zones.size() != 4:
			return _fail("Ordinary camera did not see the four rear hinge positions")
		for region in zones:
			if not Rect2i(Vector2i.ZERO, VIEW).encloses(region):
				return _fail("Rear hinge escaped the ordinary camera crop")
		paused = true
		RenderingServer.render_loop_enabled = true
		body.mesh = stock
		await RenderingServer.frame_post_draw
		var before := _pixels()
		body.mesh = candidate
		await RenderingServer.frame_post_draw
		var after := _pixels()
		body.mesh = stock
		await RenderingServer.frame_post_draw
		var repeated := _pixels()
		body.mesh = candidate
		paused = false
		if before.is_empty() or before != repeated or before.size() != after.size():
			return _fail("Stock replay or the ordinary viewport changed")
		var census := _diff(before, after, zones)
		print("GSA_PRIVATE_VAN_HINGE_NATIVE ", JSON.stringify([z, census]))
		if census[1] != 0:
			return _fail("Pixels changed outside the four hinge footprints")
		for each: Array in census[0]:
			if each[0] < 4 or each[1] < 10:
				return _fail("At least one hinge does not read from the normal distance")
	# Exercise the normal leave-Street path so queued UI and vehicle audio
	# teardown finish before a SceneTree quit. Do not carry detached A/B meshes.
	stock = null
	candidate = null
	Van._van_samples.clear()
	_key(KEY_ESCAPE, true)
	await scene_changed
	_key(KEY_ESCAPE, false)
	if current_scene.scene_file_path != "res://Title.tscn":
		return _fail("Ordinary Escape did not return to the title")
	for i in 4:
		await process_frame
	print("GSA_PRIVATE_VAN_HINGE_NATIVE_PASS 8")
	quit()


func _zones(van: StaticBody3D, camera: Camera3D) -> Array[Rect2i]:
	var zones: Array[Rect2i] = []
	for side in [-1.0, 1.0]:
		for y in [0.362, 0.722]:
			var bbox := Rect2()
			var first := true
			for x in [0.535, 0.633]:
				for h in [y, y + 0.048]:
					var p := van.to_global(Vector3(side * x, h, lerpf(1.88, 1.83, inverse_lerp(0.253, 0.952, h)) + 0.004))
					if camera.is_position_behind(p):
						return []
					var uv := camera.unproject_position(p)
					bbox = Rect2(uv, Vector2.ONE) if first else bbox.expand(uv)
					first = false
			zones.append(Rect2i(bbox.grow(2)))
	return zones

func _pixels() -> PackedByteArray:
	var img := root.get_texture().get_image()
	return PackedByteArray() if img == null or img.get_size() != VIEW else img.get_data()


func _diff(a: PackedByteArray, b: PackedByteArray, zones: Array[Rect2i]) -> Array:
	var channels := a.size() / (VIEW.x * VIEW.y)
	var totals := [[0,0],[0,0],[0,0],[0,0]]
	var outside := 0
	for i in range(VIEW.x * VIEW.y):
		var p := i * channels
		var delta := maxi(absi(a[p] - b[p]), maxi(absi(a[p+1] - b[p+1]), absi(a[p+2] - b[p+2])))
		if delta == 0:
			continue
		var point := Vector2i(i % VIEW.x, i / VIEW.x)
		var seen := false
		for k in zones.size():
			if zones[k].has_point(point):
				totals[k][0] += 1
				totals[k][1] = maxi(totals[k][1], delta)
				seen = true
				break
		outside += int(not seen)
	return [totals,outside]
