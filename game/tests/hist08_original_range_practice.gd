extends SceneTree
const Replay := preload("res://science/hist08_rain_ranges.gd")
const FIXTURES := "res://tests/fixtures/hist08_ranges/"
const BRIEFING := "res://campaign/hist_08_reference_briefing.tscn"
const PRACTICE := "res://campaign/hist_08_range_practice.tscn"


func _initialize() -> void:
	_run.call_deferred()


func _read(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + name))


func _run() -> void:
	var stations := _read("stations.json")
	if (stations.suite != "hist-08-original-range-stations/0.1.0" or stations.probes.size() != 12
			or stations.anchors.size() != 4 or stations.nearest_tie != "even"
			or int(stations.station_ids_inclusive[0]) != 0 or int(stations.station_ids_inclusive[1]) != Replay.COUNT - 1
			or stations.station_spacing_m != Replay.SPACING or absf(stations.north_offset_m - Replay.NORTH_OFFSET) > 1e-12):
		return _fail("Wrong shared Waterfront range stations")
	for case: Dictionary in stations.anchors:
		var position := Replay.origin(int(case.id))
		for axis in 3:
			if absf(position[axis] - case.enu_m[axis]) > 1e-9:
				return _fail("Original range origin changed")
	for case: Dictionary in stations.probes:
		if Replay.station_at(case.east_m) != int(case.station):
			return _fail("Original nearest station or midpoint rule changed")
	if not Replay.origin(-1).is_empty() or not Replay.origin(31).is_empty() or Replay.station_at(INF) != -1:
		return _fail("Invalid station is not a reference observation")
	print("GSA_OTA_HIST08_ORIGINAL_RANGE_STATIONS_PASS 12")

	var input := _read("inputs.json")
	var expected := _read("expected.json")
	if input.suite != "hist-08-original-range-replay/0.1.0" or input.suite != expected.suite or input.cases.size() != 6:
		return _fail("Wrong shared Waterfront range replay")
	var accepted := 0
	for case: Dictionary in input.cases:
		var row: Dictionary = expected.cases[case.id]
		var packet: Dictionary = row.observation
		var unchanged := var_to_bytes(packet)
		var pose := Replay.solve(packet, case.time_s)
		if var_to_bytes(packet) != unchanged or packet.has("position_enu_m") or packet.has("heading_rad"):
			return _fail("Replay changed or read the capture truth")
		if row.solve == null:
			if not pose.is_empty():
				return _fail("Out-of-envelope pose passed")
			continue
		accepted += 1
		if pose.get("time_s") != case.time_s or absf(pose.heading_rad-row.solve.heading_rad) > 1e-8:
			return _fail("Range pose heading or time changed")
		for i in 3:
			if absf(pose.position_enu_m[i]-row.solve.position_enu_m[i]) > 1e-7:
				return _fail("Range pose changed")
	var shown := Replay.reference_packet()
	var pinned: Dictionary = expected.cases["nominal-lane"].observation
	if accepted != 4 or shown.corridor != pinned.corridor or shown.station != int(pinned.station):
		return _fail("Practice packet differs from the shared raw observation")
	for side: String in ["front","rear"]:
		for name: String in ["origin","east","north","up"]:
			if absf(shown[side][name] - pinned[side][name]) > 1e-13:
				return _fail("A measured range changed in practice")
	var wrong := Replay.reference_packet()
	wrong.zupt_portal = 0
	if not Replay.solve(wrong,7.0).is_empty() or not Replay.solve(Replay.reference_packet(),INF).is_empty():
		return _fail("Invalid range observation passed the Waterfront gate")
	print("GSA_OTA_HIST08_ORIGINAL_RANGE_REPLAY_PASS 6")

	change_scene_to_file(BRIEFING)
	await scene_changed
	for _tab in 3:
		_physical_key(KEY_TAB)
		await process_frame
	var target := root.gui_get_focus_owner()
	if target == null or target.name != "RainRanges":
		return _fail("A keyboard player could not reach the range replay from its briefing")
	_physical_key(KEY_ENTER)
	await scene_changed
	var focus := root.gui_get_focus_owner()
	var label := current_scene.get_node("Center/Content/Result") as Label
	if (current_scene.scene_file_path != PRACTICE or not (focus is Button) or focus.name != "Recover"
			or not label.text.contains("not part")):
		return _fail("Rain replay needs a focused keyboard action without a prefilled result")
	_physical_key(KEY_ENTER)
	await process_frame
	if (not label.text.contains("E 501390.300 / N 7400836.900 / U 99.950 m")
			or not label.text.contains("11.54°") or not label.text.contains("No capture pose used")):
		return _fail("The practice result must come from the measured packet")
	var screenshot := OS.get_environment("GSA_RAIN_RANGE_SCREENSHOT")
	if not screenshot.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(screenshot) != OK:
			return _fail("Could not record the practice page")
	_physical_key(KEY_ESCAPE)
	await scene_changed
	if current_scene.scene_file_path != BRIEFING:
		return _fail("Rain replay cannot return to its original briefing")
	print("GSA_OTA_HIST08_ORIGINAL_RANGES_PRACTICE_PASS")
	quit(0)


func _physical_key(key: Key) -> void:
	for pressed: bool in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
