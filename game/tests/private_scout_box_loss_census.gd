extends "res://tests/hist_01_office_approach_smoke.gd"
const Route = preload("res://campaign/hist_01_frontages.gd")


func _run() -> void:
	if change_scene_to_file(TITLE) != OK or not await _wait_for(TITLE):
		return _fail("No normal title")
	for i in 3:
		await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(BRIEFING):
		return _fail("No native Story briefing")
	await _tap(KEY_TAB)
	await _tap(KEY_ENTER)
	if not await _wait_for(RECON):
		return _fail("No native Scout")
	var cart: Node3D = current_scene.get_node("Cart")
	if current_scene._private_box_batches.size() < 20 or current_scene._private_box_sources.size() < 100:
		return _fail("No material/shape batching scope was proven")
	print("GSA_PRIVATE_SCOUT_BOX_COUNTS ", JSON.stringify([current_scene._private_box_sources.size(),
		current_scene._private_box_batches.size()]))
	for location in range(13, 17):
		var target := Route.local_position(Route.FRONTAGES[location])
		Engine.time_scale = 12.0
		RenderingServer.render_loop_enabled = false
		_key(KEY_D, true)
		for tick in 300:
			if absf(target.x - cart.position.x) < 0.75:
				break
			await physics_frame
		_key(KEY_D, false)
		await physics_frame
		Engine.time_scale = 1.0
		RenderingServer.render_loop_enabled = true
		await physics_frame
		await process_frame
		if absf(target.x - cart.position.x) >= 0.75:
			return _fail("Could not reach facade %d: %s" % [location + 1, cart.position])


		var ordinary := PackedByteArray()
		var root_draws := 0
		for mask: int in [0, 0, 7, 0, 1, 0, 2, 0, 4, 0]:
			current_scene._private_switch_box_mask(mask)
			await process_frame
			await RenderingServer.frame_post_draw
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			if image == null or image.get_size() != Vector2i(960, 540):
				return _fail("Missing identical ordinary viewport")
			var raw := image.get_data()
			var draws := RenderingServer.viewport_get_render_info(root.get_viewport_rid(),
				RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			if ordinary.is_empty():
				ordinary = raw
				root_draws = draws
			var delta := _difference(ordinary, raw)
			print("GSA_PRIVATE_SCOUT_BOX_CONTROL ", JSON.stringify([location, mask, root_draws, draws, delta]))
			if mask == 0 and delta[0] != 0:
				return _fail("The stock view itself changed; no batching comparison")
	print("GSA_PRIVATE_SCOUT_BOX_LOSS_CENSUS_READY 4")
	quit()


func _difference(a: PackedByteArray, b: PackedByteArray) -> Array:
	if a.size() != b.size() or a.size() % (960 * 540) != 0:
		return [-1]
	var channels := a.size() / (960 * 540)
	var hits := 0
	var strong := 0
	var high := 0
	var lo := Vector2i(960, 540)
	var hi := Vector2i(-1, -1)
	for pixel in range(960 * 540):
		var i := pixel * channels
		var q := maxi(absi(a[i] - b[i]), maxi(absi(a[i+1] - b[i+1]), absi(a[i+2] - b[i+2])))
		if q > 0:
			hits += 1
			high = maxi(high, q)
			strong += int(q > 6)
			var xy := Vector2i(pixel % 960, pixel / 960)
			lo = lo.min(xy)
			hi = hi.max(xy)
	return [hits,strong,high,[lo.x,lo.y,hi.x,hi.y]]
