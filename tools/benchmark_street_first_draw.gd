extends SceneTree
## Disposable Title -> Street keyboard entry profiling, never a production
## preload. Run with fixed 60 Hz, GL Compatibility, 960x540, isolated user data.
## Warm-cache comparisons must use separate processes on the same runner.
const STREET := "res://street/street.tscn"
const MONITORS := [
	Performance.PIPELINE_COMPILATIONS_CANVAS,
	Performance.PIPELINE_COMPILATIONS_MESH,
	Performance.PIPELINE_COMPILATIONS_SURFACE,
	Performance.PIPELINE_COMPILATIONS_DRAW,
	Performance.PIPELINE_COMPILATIONS_SPECIALIZATION,
]
var _entry_us := 0
var _ready_us := 0
var _draw_us := 0
var _image_us := 0
var _before: Array[float] = []
var _after: Array[float] = []
var _image_hash := ""
var _render_counts := []
var _intervals: Array[int] = []
var _last_us := 0

func _initialize() -> void:
	_run.call_deferred()


func _fail(why: String) -> void:
	push_error(why)
	quit(1)


func _monitor_values() -> Array[float]:
	var out: Array[float] = []
	for id in MONITORS:
		out.append(Performance.get_monitor(id))
	return out


func _run() -> void:
	var data := OS.get_environment("XDG_DATA_HOME")
	if data.is_empty() or not FileAccess.file_exists(data.path_join(".ota-depot-test-marker")):
		return _fail("Use isolated benchmark data")
	var headless := OS.get_cmdline_user_args().has("--headless-entry-test")
	if (DisplayServer.get_name() == "headless") != headless:
		return _fail("Native mode requires a real render driver")
	if not headless:
		RenderingServer.frame_post_draw.connect(_draw)
	scene_changed.connect(_changed)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for i in 30:
		await physics_frame
	var button: Button = current_scene.get_node("Center/Content/Street")
	if not button.has_focus() or ResourceLoader.has_cached(STREET):
		return _fail("Expected a cold focused Street button")
	_before = _monitor_values()
	_entry_us = Time.get_ticks_usec()
	_key(true)
	await process_frame
	_key(false)
	if current_scene == null or current_scene.scene_file_path != STREET:
		await scene_changed
	if _ready_us < _entry_us:
		return _fail("Missing scene-ready witness")
	if headless:
		print("GSA_OTA_FIRST_DRAW_HEADLESS_ENTRY_TEST_PASS")
		quit()
		return
	for i in 120:
		if _intervals.size() >= 6:
			break
		await process_frame
	if _draw_us < _ready_us or _image_us < _draw_us or _image_hash.length() != 64 or _intervals.size() != 6:
		return _fail("Missing first-draw or warm interval witness")
	if root.size != Vector2i(960, 540) or RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return _fail("Unexpected native benchmark renderer or resolution")
	print("GSA_OTA_FIRST_DRAW_PROBE ", JSON.stringify({
		"enter_to_ready_us": _ready_us - _entry_us,
		"enter_to_draw_us": _draw_us - _entry_us,
		"ready_to_draw_us": _draw_us - _ready_us,
		"draw_to_readback_us": _image_us - _draw_us,
		"first_image_sha256": _image_hash,
		"pipeline_before": _before,
		"pipeline_after": _after,
		"render_counts": _render_counts,
		"post_readback_intervals_us": _intervals,
	}))
	quit()


func _key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.physical_keycode = KEY_ENTER
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _changed() -> void:
	if _entry_us > 0 and _ready_us == 0 and current_scene != null and current_scene.scene_file_path == STREET:
		_ready_us = Time.get_ticks_usec()


func _draw() -> void:
	if _ready_us == 0 or current_scene == null or current_scene.scene_file_path != STREET:
		return
	var now := Time.get_ticks_usec()
	if _draw_us == 0:
		_draw_us = now
		_after = _monitor_values()
		_render_counts = [
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		]
		var image := root.get_texture().get_image()
		_image_us = Time.get_ticks_usec()
		if image == null or image.get_size() != Vector2i(960, 540):
			return _fail("Missing 960x540 first image")
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(image.get_data())
		_image_hash = digest.finish().hex_encode()
		_last_us = Time.get_ticks_usec()
	elif _intervals.size() < 6:
		_intervals.append(now - _last_us)
		_last_us = now
