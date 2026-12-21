extends "res://tests/drive_loop_smoke.gd"
const Stock = preload("res://tests/private_parked_van_stock.gd")
const VIEW := Vector2i(960, 540)


func _run() -> void:
	var first := await _lens_from(Vector3(21.0, 0.93, -8.4), 0)
	if not first:
		return
	var second := await _lens_from(Vector3(12.1, 0.93, -8.4), 1)
	if not second:
		return
	print("GSA_PRIVATE_VAN_LENS_BILATERAL_PASS 4")
	quit()


func _lens_from(mark: Vector3, expected_lens: int) -> bool:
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
	walker.global_position = mark
	for frame in 38:
		await physics_frame
	await RenderingServer.frame_post_draw
	var camera := root.get_camera_3d()
	var lenses: Array[Rect2i] = []
	var core: Array[Vector2i] = []
	for side: float in [-1.0, 1.0]:
		var region := Rect2()
		var first := true
		for x in [0.464, 0.690]:
			for y in [-0.011, 0.105]:
				var p := van.to_global(Vector3(side * x, y, -1.936))
				if camera.is_position_behind(p):
					return _reject("The lens is behind the ordinary camera")
				var px := camera.unproject_position(p)
				region = Rect2(px, Vector2.ONE) if first else region.expand(px)
				first = false
		lenses.append(Rect2i(region.grow(2)))
		for y: float in [0.015, 0.080]:
			var uv := camera.unproject_position(van.to_global(Vector3(side * 0.577, y, -1.936)))
			core.append(Vector2i(uv.round()))
	var directional: DirectionalLight3D
	for light: DirectionalLight3D in current_scene.find_children("*", "DirectionalLight3D", false, false):
		if light.shadow_enabled:
			directional = light
			break
	if directional == null:
		return _reject("Missing original daylight")
	var stock_existing: Array[float] = []
	paused = true
	for mode in ["existing_daylight", "direct_light_diagnostic"]:
		if mode == "direct_light_diagnostic":
			directional.rotation_degrees = Vector3(-24.0, 0.0, 0.0)
			directional.shadow_enabled = false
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
			return _reject("Stock renderer or normal viewport changed")
		var result := _diff(before, fresh, lenses)
		var stock_luma := _at_lenses(before, core)
		var trial_luma := _at_lenses(fresh, core)
		if mode == "existing_daylight":
			stock_existing = stock_luma
		elif absf(stock_luma[expected_lens * 2] - stock_existing[expected_lens * 2]) < 0.04:
			return _reject("The direct light did not materially change the original lens lighting")
		var lift := []
		for side in [0, 2]:
			lift.append(trial_luma[side + 1] - trial_luma[side] - (stock_luma[side + 1] - stock_luma[side]))
		print("GSA_PRIVATE_VAN_LENS_NATIVE_LEVELS ", JSON.stringify([expected_lens,mode,stock_luma,trial_luma,lift]))
		if lift[expected_lens] < 0.04:
			return _reject("No visible top-to-bottom lens shading from the ordinary camera")
		print("GSA_PRIVATE_VAN_LENS_NATIVE_CENSUS ", JSON.stringify([expected_lens,mode,result,str(lenses)]))
		if result[0] < 20 or result[1] != 0:
			return _reject("Insufficient visible change or changes outside original lamp footprints")
	paused = false
	return true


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

func _at_lenses(image: PackedByteArray, core: Array[Vector2i]) -> Array[float]:
	var values: Array[float] = []
	var ch := image.size() / (VIEW.x * VIEW.y)
	for at in core:
		var i := (at.y * VIEW.x + at.x) * ch
		values.append((0.2126 * image[i] + 0.7152 * image[i+1] + 0.0722 * image[i+2]) / 255.0)
	return values

func _reject(reason: String) -> bool:
	paused = false
	_fail(reason)
	return false
