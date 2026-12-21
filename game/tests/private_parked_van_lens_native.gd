extends "res://tests/drive_loop_smoke.gd"
const Stock = preload("res://tests/private_parked_van_stock.gd")
const VIEW := Vector2i(960, 540)


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Node3D = current_scene.get_node("Walker")
	var van: Node3D = current_scene.get_node("DepotPanelVan")
	var body: MeshInstance3D = van.get_node("PanelVanBody")
	var built := Stock.new().make_van()
	var stock: Mesh = built.get_node("PanelVanBody").mesh
	built.free()
	var candidate := body.mesh
	walker.global_position = Vector3(21.0, 0.93, -8.4)
	for frame in 38:
		await physics_frame
	await RenderingServer.frame_post_draw
	var camera := root.get_camera_3d()
	var lenses: Array[Rect2i] = []
	for side: float in [-1.0, 1.0]:
		var region := Rect2()
		var first := true
		for x in [0.464, 0.690]:
			for y in [-0.011, 0.105]:
				var p := van.to_global(Vector3(side * x, y, -1.936))
				if camera.is_position_behind(p):
					return _fail("The lens is behind the ordinary camera")
				var px := camera.unproject_position(p)
				region = Rect2(px, Vector2.ONE) if first else region.expand(px)
				first = false
		lenses.append(Rect2i(region.grow(2)))
	var directional: DirectionalLight3D
	for light: DirectionalLight3D in current_scene.find_children("*", "DirectionalLight3D", false, false):
		if light.shadow_enabled:
			directional = light
			break
	if directional == null:
		return _fail("Missing original daylight")
	var sun := directional.light_energy
	paused = true
	for mode in ["existing_daylight", "ambient_only_diagnostic"]:
		directional.light_energy = sun if mode == "existing_daylight" else 0.0
		body.mesh = stock
		await RenderingServer.frame_post_draw
		var before := _pixels()
		body.mesh = candidate
		await RenderingServer.frame_post_draw
		var fresh := _pixels()
		body.mesh = stock
		await RenderingServer.frame_post_draw
		var restored := _pixels()
		if before.is_empty() or not before == restored or before.size() != fresh.size():
			return _fail("Stock renderer or normal viewport changed")
		var result := _diff(before, fresh, lenses)
		print("GSA_PRIVATE_VAN_LENS_NATIVE_CENSUS ", JSON.stringify([mode, result, str(lenses)]))
		if result[0] < 20 or result[1] != 0:
			return _fail("Insufficient visible change or changes outside original lamp footprints")
	print("GSA_PRIVATE_VAN_LENS_NATIVE_PASS 2")
	quit()


func _pixels() -> PackedByteArray:
	var img := root.get_texture().get_image()
	return PackedByteArray() if img == null or img.get_size() != VIEW else img.get_data()


func _diff(a: PackedByteArray, b: PackedByteArray, lenses: Array[Rect2i]) -> Array:
	var channels := a.size() / (VIEW.x * VIEW.y)
	var inside := 0
	var outside := 0
	var max_channel := 0
	for i in range(VIEW.x * VIEW.y):
		var p := i * channels
		var delta := maxi(absi(a[p] - b[p]), maxi(absi(a[p+1] - b[p+1]), absi(a[p+2] - b[p+2])))
		if delta == 0:
			continue
		max_channel = maxi(max_channel, delta)
		var here := Vector2i(i % VIEW.x, i / VIEW.x)
		if lenses[0].has_point(here) or lenses[1].has_point(here):
			inside += 1
		else:
			outside += 1
	return [inside, outside, max_channel]
