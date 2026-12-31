extends SceneTree
## Exercise normal keyboard entry before loading either procedural author.
const Factory = preload("res://street/street_parked_factory.gd")
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	if (ResourceLoader.has_cached(Factory.PICKUP_AUTHOR) or ResourceLoader.has_cached(Factory.VAN_AUTHOR)
			or ResourceLoader.has_cached(Factory.Bank.PROCEDURAL_SOURCE)
			or ResourceLoader.has_cached("res://street/street_vehicle_builder.gd")):
		return _fail("Title unexpectedly loaded a parked author")
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Street must have ordinary title focus")
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await process_frame
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	await scene_changed
	if (ResourceLoader.has_cached(Factory.PICKUP_AUTHOR) or ResourceLoader.has_cached(Factory.VAN_AUTHOR)
			or ResourceLoader.has_cached(Factory.Bank.PROCEDURAL_SOURCE)
			or ResourceLoader.has_cached("res://street/street_vehicle_builder.gd")):
		return _fail("Stock Street must not load parked author scripts")
	if not Factory.read_pickup("res://street/missing_pickup_samples.zst").is_empty() or not Factory.read_van("res://street/missing_van_samples.zst").is_empty():
		return _fail("Missing bank did not fail closed")
	var pickup_script := load(Factory.PICKUP_AUTHOR) as Script
	var van_script := load(Factory.VAN_AUTHOR) as Script
	if not ResourceLoader.has_cached(Factory.Bank.PROCEDURAL_SOURCE):
		return _fail("Explicit authors must acquire the shared procedural script")
	var pickup: StaticBody3D = pickup_script.new().make_pickup()
	var van: StaticBody3D = van_script.new().make_van()
	var a := Factory.read_pickup()
	var b := Factory.read_van()
	var exact := (not a.is_empty() and not b.is_empty()
		and var_to_bytes(a) == var_to_bytes(pickup_script._pickup_samples)
		and var_to_bytes(b) == var_to_bytes(van_script._van_samples)
		and _same(current_scene.get_node("DepotServicePickup"), pickup, "ServicePickupBody")
		and _same(current_scene.get_node("DepotPanelVan"), van, "PanelVanBody"))
	pickup.free()
	van.free()
	if not exact:return _fail("Baked parked geometry, material, or collision differs from author")
	var scene_id := current_scene.get_instance_id()
	var playbacks: Array[WeakRef] = []
	for child in current_scene.get_node("VehicleAudio").get_children():
		if child is AudioStreamPlayer and child.playing:
			var playback: AudioStreamPlayback = child.get_stream_playback()
			if playback != null: playbacks.append(weakref(playback))
	unload_current_scene()
	# The mixer uses real time even during a fixed-FPS headless run.
	# Do not quit immediately after the geometry marker: that can race
	# native audio teardown and stall the whole survey-detail lane.
	var minimum := Time.get_ticks_msec() + 350
	var deadline := Time.get_ticks_msec() + 2000
	for i in 4: await process_frame
	while (Time.get_ticks_msec() < minimum or playbacks.any(func(ref): return ref.get_ref() != null)) \
			and Time.get_ticks_msec() < deadline:
		OS.delay_msec(10)
		await process_frame
	if is_instance_id_valid(scene_id) or playbacks.any(func(ref): return ref.get_ref() != null):
		return _fail("Street scene or vehicle playback did not release")
	print("GSA_OTA_PARKED_GEOMETRY_BANK_EXACT_PASS 2")
	quit.call_deferred()
func _same(live: StaticBody3D, authored: StaticBody3D, node_name: String) -> bool:
	var a: MeshInstance3D = live.get_node(node_name)
	var b: MeshInstance3D = authored.get_node(node_name)
	var ac: CollisionShape3D = live.get_child(1)
	var bc: CollisionShape3D = authored.get_child(1)
	var am: StandardMaterial3D = a.material_override
	var bm: StandardMaterial3D = b.material_override
	return (a.mesh.get_aabb() == b.mesh.get_aabb()
		and var_to_bytes(a.mesh.surface_get_arrays(0)) == var_to_bytes(b.mesh.surface_get_arrays(0))
		and ac.transform == bc.transform and ac.shape.size == bc.shape.size
		and am.albedo_texture == bm.albedo_texture and am.roughness == bm.roughness
		and am.vertex_color_use_as_albedo == bm.vertex_color_use_as_albedo
		and am.vertex_color_is_srgb == bm.vertex_color_is_srgb and am.texture_filter == bm.texture_filter)
func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
