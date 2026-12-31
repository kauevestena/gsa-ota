extends "res://tests/depot_pickup_smoke.gd"

const VIEW := Vector2i(960, 540)
var _prior: ArrayMesh
var _seen := 0

class StockRail extends "res://street/street_service_pickup.gd":
	func _bed_rail_tones() -> PackedColorArray:
		var tone := OCHRE.lightened(0.08)
		return PackedColorArray([tone, tone, tone, tone])


func _run() -> void:
	root.size = VIEW
	Pickup._pickup_samples = []
	var stock := StockRail.new().make_pickup()
	_prior = stock.get_node("ServicePickupBody").mesh
	stock.free()
	Pickup._pickup_samples = []
	await super()


func _street() -> void:
	if current_scene != null and current_scene.scene_file_path == "res://street/street.tscn":
		await _retire_review_audio(false)
	await super()


func _before_review_leaves_street() -> void:
	_prior = null
	await _retire_review_audio(true)


func _retire_review_audio(after_drive: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Let the native renderer's Dummy mixer catch up with the fixed-tick
	# capture before freeing the two Street scenes. Do this only after
	# recording each camera view and with movement keys already released.
	var walker := current_scene.get_node("Walker")
	var footsteps := walker._footsteps as AudioStreamPlayer3D
	if footsteps != null:
		var deadline := Time.get_ticks_msec() + 800
		while footsteps.playing and Time.get_ticks_msec() < deadline:
			OS.delay_msec(4)
			await process_frame
		if footsteps.playing:
			_fail("The final walking playback did not retire before the next Street scene.")
			return
	var drive_audio := current_scene.get_node("VehicleAudio")
	drive_audio.set_process(false)
	for sound: AudioStreamPlayer in drive_audio.find_children("*", "AudioStreamPlayer", true, false):
		sound.stop()
	var grace := maxi(60, ceili(AudioServer.get_output_latency() * 2000.0))
	var deadline := Time.get_ticks_msec() + grace
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(4)
		await process_frame
	if after_drive:
		print("GSA_OTA_PICKUP_BED_RAIL_MIX_RETIRED_PASS")


func _capture(label: String, minimum_width: float, center := PARKING) -> bool:
	if not await super(label, minimum_width, center):
		return false
	if label == "wagon":
		return true
	var body := current_scene.get_node("DepotServicePickup") as StaticBody3D
	var shell := body.get_node("ServicePickupBody") as MeshInstance3D
	var present := shell.mesh as ArrayMesh
	if not _scope(present):
		_fail("The protective cap must change only the twelve rail corners.")
		return false
	var camera := root.get_camera_3d()
	var bounds: Array[Rect2i] = []
	for side: float in [-1.0, 1.0]:
		var mask := Rect2()
		for outer: float in [0.72, 0.866]:
			for z: float in [Pickup.BED_START, Pickup.BED_END]:
				var world := body.to_global(Vector3(outer * side, Pickup.RAIL_HEIGHT, z))
				if camera.is_position_behind(world):
					_fail("The ordinary camera cannot see the rail.")
					return false
				var px := camera.unproject_position(world)
				mask = Rect2(px, Vector2.ONE) if mask == Rect2() else mask.expand(px)
		if not Rect2(Vector2.ZERO, Vector2(VIEW)).grow(-8).encloses(mask):
			_fail("The original pickup rail is clipped.")
			return false
		bounds.append(Rect2i(mask.grow(4.0)))
	if DisplayServer.get_name() != "headless":
		var previous_loop := RenderingServer.render_loop_enabled
		RenderingServer.render_loop_enabled = false
		shell.mesh = _prior
		var a := _raster()
		shell.mesh = present
		var b := _raster()
		shell.mesh = _prior
		var repeat := _raster()
		shell.mesh = present
		RenderingServer.render_loop_enabled = previous_loop
		if a == null or b == null or repeat == null or a.get_size() != VIEW or b.get_size() != VIEW 				or a.get_format() != b.get_format() or a.get_data() != repeat.get_data():
			_fail("Stationary rail frames are not a stable before/after comparison.")
			return false
		var count := 0
		var outside := 0
		var peak := 0
		var old := a.get_data()
		var changed := b.get_data()
		var bytes := 4 if a.get_format() == Image.FORMAT_RGBA8 else 3
		if old.size() != VIEW.x * VIEW.y * bytes or changed.size() != old.size():
			_fail("Unexpected Street image layout.")
			return false
		for i in VIEW.x * VIEW.y:
			var at := i * bytes
			var delta := maxi(absi(old[at] - changed[at]), maxi(absi(old[at + 1] - changed[at + 1]), absi(old[at + 2] - changed[at + 2])))
			if delta == 0:
				continue
			var pt := Vector2i(i % VIEW.x, i / VIEW.x)
			if bounds[0].has_point(pt) or bounds[1].has_point(pt):
				count += 1
				peak = maxi(peak, delta)
			else:
				outside += 1
		print("GSA_OTA_PICKUP_BED_RAIL_RASTER ", JSON.stringify([label, count, outside, peak]))
		if count < 12 or outside != 0 or peak < 6:
			_fail("The protective cap is not visibly scoped at gameplay distance.")
			return false
		if not _output.is_empty() and (a.save_png(_output.path_join("pickup-rail-" + label + "-before.png")) != OK 				or b.save_png(_output.path_join("pickup-rail-" + label + "-after.png")) != OK):
			_fail("Could not preserve matched pickup rail images.")
			return false
	_seen += 1
	if _seen == 2:
		print("GSA_OTA_PICKUP_BED_RAIL_FRAMING_PASS 2" if DisplayServer.get_name() == "headless" else "GSA_OTA_PICKUP_BED_RAIL_NATIVE_PASS 2")
	return true


func _raster() -> Image:
	RenderingServer.force_draw(true, 0.0)
	return root.get_texture().get_image()


func _scope(present: ArrayMesh) -> bool:
	if present.get_surface_count() != 1 or _prior.get_aabb() != present.get_aabb() or _prior.get_faces() != present.get_faces():
		return false
	var a := _prior.surface_get_arrays(0)
	var b := present.surface_get_arrays(0)
	var old: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var next: PackedInt32Array = b[Mesh.ARRAY_INDEX]
	if old.size() != next.size():
		return false
	var changed := Vector2i.ZERO
	for i in next.size():
		var u := old[i]
		var v := next[i]
		for attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV]:
			if a[attr][u] != b[attr][v]:
				return false
		if a[Mesh.ARRAY_COLOR][u] == b[Mesh.ARRAY_COLOR][v]:
			continue
		var loc: Vector3 = b[Mesh.ARRAY_VERTEX][v]
		var base: Color = a[Mesh.ARRAY_COLOR][u]
		var color: Color = b[Mesh.ARRAY_COLOR][v]
		var inner := is_equal_approx(absf(loc.x), 0.72)
		if not _same_color8(base, Pickup.OCHRE.lightened(0.08)) or not is_equal_approx(loc.y, Pickup.RAIL_HEIGHT) 				or (not inner and not is_equal_approx(absf(loc.x), 0.866)) 				or (not is_equal_approx(loc.z, Pickup.BED_START) and not is_equal_approx(loc.z, Pickup.BED_END)) 				or not _same_color8(color, Color("#4c5149") if inner else Color("#82745d")):
			print("GSA_OTA_PICKUP_BED_RAIL_SCOPE_REJECT ", [loc, base, color])
			return false
		changed[int(loc.x > 0.0)] += 1
	print("GSA_OTA_PICKUP_BED_RAIL_SCOPE ", changed)
	return changed == Vector2i(6, 6)


func _same_color8(actual: Color, intended: Color) -> bool:
	# ArrayMesh stores vertex pigments at eight bits per channel.
	for channel in 4:
		if absf(actual[channel] - intended[channel]) > 1.0 / 255.0:
			return false
	return true
