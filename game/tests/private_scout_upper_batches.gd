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
	var ids := {}
	if current_scene._private_box_batches.size() != 10 or current_scene._private_box_sources.size() != 160:
		return _fail("No material/shape batching scope was proven")
	var transforms := {}
	for shape: MeshInstance3D in current_scene._private_box_sources:
		var k := _box_key(shape.mesh, shape.material_override, shape.transform)
		if transforms.has(k):
			return _fail("The stock source group contains a duplicate")
		transforms[k] = shape.cast_shadow
	for group: MultiMeshInstance3D in current_scene._private_box_batches:
		var mesh := group.multimesh
		for i in mesh.instance_count:
			var pose := mesh.get_instance_transform(i)
			var k := _box_key(mesh.mesh, group.material_override, pose)
			if not transforms.has(k) or transforms[k] != group.cast_shadow:
				return _fail("The native instance transform or shadow mode is not exact")
			transforms.erase(k)
	if not transforms.is_empty():
		return _fail("Native batch lost an upper window or sill")
	print("GSA_PRIVATE_SCOUT_BOX_COUNTS ", JSON.stringify([current_scene._private_box_sources.size(),
		current_scene._private_box_batches.size()]))
	var total := 0
	var prior_pose := {}
	var last_trigger := -1
	for location in range(13, 19):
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

		var baseline: Dictionary = {}
		var receipt: Dictionary = {}
		var screen := PackedByteArray()
		# Compare identical ordinary frames before touching capture counters or HUD.
		for batch_mode: bool in [false, true]:
			current_scene._private_switch_box_batches(batch_mode)
			await process_frame
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			if frame == null or frame.get_size() != Vector2i(960, 540):
				return _fail("Missing ordinary Scout view")
			if screen.is_empty():
				screen = frame.get_data()
			elif screen != frame.get_data():
				return _fail("Ordinary camera pixel bytes changed")
		var order := [true, false, true, true, false] if location == 13 \
			else ([false, true, true, false] if location % 2 == 1 else [true, false, false, true])
		for batch_mode: bool in order:
			current_scene._private_switch_box_batches(batch_mode)
			await process_frame
			await RenderingServer.frame_post_draw
			var frame_us: Array[int] = []
			var prior := Time.get_ticks_usec()
			for i in 10:
				await RenderingServer.frame_post_draw
				var now := Time.get_ticks_usec()
				frame_us.append(now - prior)
				prior = now
			var draws := RenderingServer.viewport_get_render_info(root.get_viewport_rid(),
				RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
			print("GSA_PRIVATE_SCOUT_UPPER_FRAME ", JSON.stringify([location, batch_mode, total, draws, frame_us]))
			await _tap(KEY_C)
			var preview: Control = current_scene.get_node("HUD/PhotoPreview")
			for tick in 55:
				if preview.visible:
					break
				await process_frame
			if not preview.visible:
				return _fail("Shutter failed at the real frontage")
			var row: Dictionary = current_scene.camera_observation_at(total)
			var fact: Dictionary = current_scene.photo_support_at(total)
			if row.is_empty() or fact.is_empty() or ids.has(row.metadata.capture_id) \
					or row.metadata.intended_frontage != Route.FRONTAGES[location][0]:
				return _fail("Wrong capture, receipt, or identity")
			var trigger: int = row.metadata.trigger_monotonic_usec
			if trigger <= last_trigger:
				return _fail("Each shutter press must have its own timestamp")
			last_trigger = trigger
			ids[row.metadata.capture_id] = true
			var meta: Dictionary = row.metadata.duplicate()
			meta.erase("capture_id")
			meta.erase("trigger_monotonic_usec")
			fact.erase("capture_id")
			if baseline.is_empty():
				if not prior_pose.is_empty() and (meta.pose == prior_pose.pose or row.png == prior_pose.png):
					return _fail("A moved sightline retained a stale photo")
				baseline = {"meta": meta, "png": row.png}
				receipt = fact
				prior_pose = {"pose": meta.pose, "png": row.png}
			elif meta != baseline.meta or row.png != baseline.png or fact != receipt:
				return _fail("Pixel bytes, optics, or framing changed at the same viewpoint")
			total += 1
			await _tap(KEY_ESCAPE)
			await physics_frame
	if total != 25:
		return _fail("Incomplete interleaved fixture")
	await _tap(KEY_U)
	var expected := Store.load_slot(1, Store.VAULT, true)
	if expected.status != "verified" or expected.records.size() != total:
		return _fail("The protected copy lost real observation records")
	await _drive(KEY_D, 119)
	await _tap(KEY_SPACE)
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	if not desk.visible or desk._records != expected.records:
		return _fail("The real Office did not open the verified comparison")
	await _tap(KEY_J)
	if not desk.get_node("ReviewStatus/Geometry").text.begins_with("Geometry only:"):
		return _fail("Office review stopped recognizing the protected set")
	print("GSA_PRIVATE_SCOUT_UPPER_SCOPE_PASS 25")
	quit()


func _box_key(mesh: Mesh, paint: Material, loc: Transform3D) -> String:
	return "%d/%d/%s" % [mesh.get_instance_id(), paint.get_instance_id(), var_to_str(loc)]
