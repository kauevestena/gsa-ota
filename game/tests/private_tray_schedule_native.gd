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
	for location in range(13, 20):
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
		await _tap(KEY_C)
		var preview: Control = current_scene.get_node("HUD/PhotoPreview")
		for tick in 55:
			if preview.visible:
				break
			await process_frame
		if not preview.visible:
			return _fail("Shutter failed at facade %d: %s; %s" % [location + 1, cart.position,
				current_scene.get_node("HUD/Status").text])
		var row: Dictionary = current_scene.camera_observation_at(ids.size())
		if row.is_empty() or ids.has(row.metadata.png_sha256) \
				or row.metadata.intended_frontage != Route.FRONTAGES[location][0]:
			return _fail("Wrong or repeated real capture at facade %d" % (location + 1))
		ids[row.metadata.png_sha256] = true
		await _tap(KEY_ESCAPE)
		await physics_frame
	await _tap(KEY_U)
	var expected := Store.load_slot(1, Store.VAULT, true)
	if expected.status != "verified" or expected.records.size() != 7:
		return _fail("The real protected copy lacks the seven inputs")
	print("GSA_OTA_TRAY_CPU_MAX ", FileAccess.get_file_as_string("/sys/fs/cgroup/cpu.max").strip_edges())
	var status := FileAccess.get_file_as_string("/proc/self/status")
	for line: String in status.split("\n"):
		if line.begins_with("Cpus_allowed_list:"):
			print("GSA_OTA_TRAY_CPU_ALLOWED ", line.get_slice(":", 1).strip_edges())
	await _drive(KEY_D, 95)
	await _tap(KEY_SPACE)
	var desk: Control = current_scene.get_node("HUD/CustodyView")
	if not desk.visible or desk._records != expected.records:
		return _fail("The Office did not show the verified batch")
	await _tap(KEY_K)
	if not desk.get_node("InputTray").visible:
		return _fail("The protected tray did not open")
	var actual: Control = desk.get_node("InputTray/Tiles")
	var pngs: Array[PackedByteArray] = []
	for row: Dictionary in expected.records:
		pngs.append(row.png)
	var images: Array[PackedByteArray] = []
	for i in pngs.size():
		var ph := _decode(pngs[i], expected.first_image.duplicate() if i == 0 else null)
		images.append(ph.get_data())
		if i < 4:
			var shown: TextureRect = actual.get_child(i).get_node("Image")
			if shown.texture == null or shown.texture.get_image().get_data() != images[i]:
				return _fail("Kernel does not match the actual rendered tray tile")
	await _tap(KEY_K)
	for title: int in [0, 1]:
		var offset := title * 4
		var batch := pngs.slice(offset, mini(offset + 4, pngs.size()))
		var first: Image = expected.first_image if offset == 0 else null
		var all_times := [[],[],[]]
		for warm in 3:
			_bench(batch, first, warm)
		for mode in [0,1,2,2,1,0,2,1,0,0,1,2,0,1,2,2,1,0]:
			var receipt := _bench(batch, first, mode)
			all_times[mode].append(receipt[0])
			for i in batch.size():
				if receipt[1][i].get_data() != images[offset+i]:
					return _fail("Candidate changed a protected thumbnail pixel or row")
		print("GSA_OTA_TRAY_SCHEDULE_AB ", JSON.stringify([title,batch.size(),all_times]))
	if desk._records != expected.records:
		return _fail("Diagnostic modified the verified records")
	print("GSA_OTA_TRAY_NATIVE_SCHEDULE_PASS 7")
	quit()


func _bench(batch: Array[PackedByteArray], first: Image, mode: int) -> Array:
	var results: Array[Image] = []
	results.resize(batch.size())
	var cached := first.duplicate() as Image if first != null else null
	var decode := func(i: int) -> void:
		results[i] = _decode(batch[i], cached if i == 0 else null)
	var before := Time.get_ticks_usec()
	if mode == 1:
		# One worker and the caller process alternate slots. No shared
		# writable Image and no texture upload on the worker.
		var odd := func() -> void:
			for i in range(1, batch.size(), 2):
				decode.call(i)
		var one := WorkerThreadPool.add_task(odd)
		for i in range(0, batch.size(), 2):
			decode.call(i)
		WorkerThreadPool.wait_for_task_completion(one)
	else:
		var group := WorkerThreadPool.add_group_task(decode, batch.size(), 2 if mode == 0 else mini(4,batch.size()))
		WorkerThreadPool.wait_for_group_task_completion(group)
	return [Time.get_ticks_usec() - before, results]


static func _decode(png: PackedByteArray, prepared: Image = null) -> Image:
	var image := prepared
	if image == null:
		image = Image.new()
		assert(image.load_png_from_buffer(png) == OK)
	image.resize(320,180,Image.INTERPOLATE_BILINEAR)
	return image
