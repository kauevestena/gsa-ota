extends SceneTree
## Isolated Title -> first Street draw. No gameplay or production timing changes.

var _entered_us := 0
var _scene_ready_us := 0
var _first_draw_us := 0
var _first_frame_digest := ""
var _headless := false

func _initialize() -> void:
	_run.call_deferred()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)

func _ready_stamp() -> void:
	if current_scene.scene_file_path == "res://street/street.tscn":
		_scene_ready_us = Time.get_ticks_usec()

func _draw_stamp() -> void:
	if _entered_us > 0 and _first_draw_us == 0 and current_scene != null and current_scene.scene_file_path == "res://street/street.tscn":
		_first_draw_us = Time.get_ticks_usec()
		# Readback deliberately follows the measurement, not included in it.
		var frame := root.get_texture().get_image()
		if frame != null and frame.get_size() == Vector2i(960, 540):
			var hash := HashingContext.new()
			hash.start(HashingContext.HASH_SHA256)
			hash.update(frame.get_data())
			_first_frame_digest = hash.finish().hex_encode()

func _key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.physical_keycode = KEY_ENTER
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _run() -> void:
	var data := OS.get_environment("XDG_DATA_HOME")
	if data.is_empty() or not FileAccess.file_exists(data.path_join(".ota-depot-test-marker")):
		return _fail("Use a fresh isolated save root")
	_headless = DisplayServer.get_name() == "headless"
	if _headless != ("--census-only" in OS.get_cmdline_user_args()):
		return _fail("Rendered entry required unless explicitly checking source in headless mode")
	scene_changed.connect(_ready_stamp)
	if not _headless:
		RenderingServer.frame_post_draw.connect(_draw_stamp)
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for i in 30:
		await physics_frame
	if not current_scene.get_node("Center/Content/Street").has_focus():
		return _fail("Expected cold keyboard-focused Title")
	_entered_us = Time.get_ticks_usec()
	_key(true)
	await process_frame
	_key(false)
	if current_scene == null or current_scene.scene_file_path != "res://street/street.tscn":
		await scene_changed
	if _headless:
		if current_scene.scene_file_path != "res://street/street.tscn" or _scene_ready_us < _entered_us:
			return _fail("Prepared Title to Street path failed")
		print("GSA_OTA_ENTRY_CACHE_CENSUS_PASS")
		quit()
		return
	for i in 12:
		if _first_draw_us > 0:
			break
		await process_frame
	if _scene_ready_us < _entered_us or _first_draw_us < _scene_ready_us or _first_frame_digest.length() != 64:
		return _fail("Missing first-render evidence")
	print("GSA_OTA_ENTRY_CACHE_PROFILE ", JSON.stringify({"scene_ready_us":_scene_ready_us-_entered_us,
		"first_draw_us":_first_draw_us-_entered_us, "ready_to_draw_us":_first_draw_us-_scene_ready_us,
		"first_frame_sha256":_first_frame_digest, "renderer":RenderingServer.get_current_rendering_method(),
		"adapter":RenderingServer.get_video_adapter_name()}))
	quit()
