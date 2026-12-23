extends Control

const TITLE_IDLE_SLEEP_US := 2000

var _loading_status: Label
var _opening_street := false
var _idle_os_override := false
var _idle_saved_sleep := 0


func _ready() -> void:
	$Center/Content/Street.pressed.connect(_open_street)
	$Center/Content/Street.grab_focus()
	$StoryBriefing.pressed.connect(_open_story_briefing)
	$ParkSprint.pressed.connect(_open_park_sprint)
	if DisplayServer.get_name() != "headless":
		var status: Label = $Center/Content/BuildStatus
		_loading_status = status.duplicate() as Label
		_loading_status.text = "Opening the Depot Quarter…"
		_loading_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_loading_status.self_modulate.a = 0.0
		status.add_child(_loading_status)
		_loading_status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	$Center/Content/Ordinary.pressed.connect(_start.bind("ordinary"))
	$Center/Content/Calm.pressed.connect(_start.bind("calm"))
	if OS.get_cmdline_user_args().has("--boot-smoke"):
		if $Center/Content/GameTitle.text != "GSA OTA":
			get_tree().quit(1)
			return
		print("GSA_OTA_TITLE_READY")
		if OS.get_cmdline_user_args().has("--verify-viaduct-lesson"):
			_verify_packaged_viaduct.call_deferred()
		else:
			get_tree().quit()
	elif OS.get_cmdline_user_args().has("--boot-park-sprint-smoke"):
		_open_park_sprint.call_deferred()
	elif OS.get_cmdline_user_args().has("--boot-street-smoke"):
		if OS.get_cmdline_user_args().has("--verify-torso-bank"):
			load("res://street/street_torso_bank.gd").begin_boot_probe()
		if OS.get_cmdline_user_args().has("--verify-headwear-bank"):
			load("res://street/street_headwear_bank.gd").begin_boot_probe()
		if OS.get_cmdline_user_args().has("--measure-street-entry"):
			_measure_keyboard_entry.call_deferred()
		else:
			_open_street.call_deferred()
	else:
		_begin_title_idle()


# Only the explicit native benchmark exercises this path. The normal
# button handler remains the production entrypoint; no preloading.
func _measure_keyboard_entry() -> void:
	var tree := get_tree()
	await tree.process_frame
	if not $Center/Content/Street.has_focus() or ResourceLoader.has_cached("res://street/street.tscn"):
		push_error("Expected cold focused Street entry")
		tree.quit(1)
		return
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	tree.set_meta("gsa_street_measure_start_us", Time.get_ticks_usec())
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()


# Run only in the explicit package smoke. Exercise the shipped scene and data
# together because loose source-tree JSON can hide a missing export include.
func _verify_packaged_viaduct() -> void:
	var lesson: PackedScene = load("res://campaign/hist_07_viaduct_panel_lesson.tscn")
	if lesson == null:
		push_error("Viaduct panel lesson is missing from the package")
		get_tree().quit(1)
		return
	var probe := lesson.instantiate()
	add_child(probe)
	var content := probe.get_node("Center/Content")
	for pair in [["Bias", "Pass · 0.000 m RMSE"], ["Opposite", "Fail · 0.240 m RMSE"],
			["Missing", "Not enough evidence"]]:
		var button: Button = content.get_node("Examples/" + pair[0])
		if button.disabled:
			push_error("Packaged viaduct panel example is unavailable: " + pair[0])
			get_tree().quit(1)
			return
		button.pressed.emit()
		if not content.get_node("Relative").text.ends_with(pair[1]):
			push_error("Packaged viaduct panel example failed: " + pair[0])
			get_tree().quit(1)
			return
	print("GSA_OTA_PACKAGED_VIADUCT_LESSON_PASS 3")
	var grid_lesson: PackedScene = load("res://campaign/hist_07_viaduct_grid_lesson.tscn")
	if grid_lesson == null:
		push_error("Viaduct coverage lesson is missing from the package")
		get_tree().quit(1)
		return
	probe.hide()
	var grid_probe := grid_lesson.instantiate()
	add_child(grid_probe)
	var grid_content := grid_probe.get_node("Center/Content")
	grid_content.get_node("Examples/Sparse").pressed.emit()
	if not grid_content.get_node("Coverage").text.contains("89/100") or \
			not grid_content.get_node("Density").text.contains("5.0000"):
		push_error("Packaged viaduct coverage lesson failed on the equal-count case")
		get_tree().quit(1)
		return
	print("GSA_OTA_PACKAGED_VIADUCT_GRID_PASS")
	get_tree().quit()


func _begin_title_idle() -> void:
	# A static menu needs new frames only when something redraws. Scripted
	# and recorded runs still need their original frame cadence.
	var args := OS.get_cmdline_args()
	if DisplayServer.get_name() == "headless" or not Engine.get_write_movie_path().is_empty() or \
			"--script" in args or "-s" in args or OS.low_processor_usage_mode:
		return
	_idle_os_override = true
	_idle_saved_sleep = OS.low_processor_usage_mode_sleep_usec
	OS.low_processor_usage_mode_sleep_usec = TITLE_IDLE_SLEEP_US
	OS.low_processor_usage_mode = true


func _restore_render_loop_mode() -> void:
	if not _idle_os_override:
		return
	_idle_os_override = false
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = _idle_saved_sleep


func _exit_tree() -> void:
	_restore_render_loop_mode()


func _start(profile: String) -> void:
	if _opening_street:
		return
	_restore_render_loop_mode()
	var tree := get_tree()
	tree.set_meta("survey_profile", profile)
	if tree.change_scene_to_file("res://training/training.tscn") == OK and tree.has_meta("depot_shader_palette"):
		tree.remove_meta("depot_shader_palette")


func _open_street() -> void:
	if _opening_street:
		return
	_opening_street = true
	_restore_render_loop_mode()
	if (is_instance_valid(_loading_status) and RenderingServer.render_loop_enabled
			and get_window().mode != Window.MODE_MINIMIZED):
		var status: Label = $Center/Content/BuildStatus
		status.self_modulate.a = 0.0
		_loading_status.self_modulate.a = 1.0
		# Present only submitted canvas changes, without advancing physics
		# or the global MovieWriter/audio block timeline.
		RenderingServer.force_draw(true, 0.0)
	var tree := get_tree()
	var measuring := tree.has_meta("gsa_street_measure_start_us")
	if measuring:
		tree.set_meta("gsa_street_measure_open_us", Time.get_ticks_usec())
	var error: Error
	if measuring and OS.get_cmdline_user_args().has("--measure-street-stages"):
		# Benchmark-only equivalent of Godot 4.7.2 SceneTree::change_scene_to_file.
		# Default ResourceLoader cache behavior, same main-thread instantiate and submit.
		var probe_path := ""
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--measure-street-dependency="):
				probe_path = arg.trim_prefix("--measure-street-dependency=")
		var held: Resource
		if not probe_path.is_empty():
			const ALLOWED := ["res://street/street_human.gd", "res://street/survey_car.gd",
				"res://street/walker.gd", "res://street/street_vehicle_art.gd", "res://street/street_face.gd",
				"res://street/street_wardrobe.gd", "res://street/street_survey.gd"]
			if not probe_path in ALLOWED or ResourceLoader.has_cached(probe_path):
				push_error("Expected uncached allowlisted diagnostic resource")
				tree.quit(1)
				return
			held = ResourceLoader.load(probe_path)
			if held == null:
				push_error("Diagnostic dependency load failed")
				tree.quit(1)
				return
		var dependency_done_us := Time.get_ticks_usec()
		var packed: PackedScene = ResourceLoader.load("res://street/street.tscn")
		var loaded_us := Time.get_ticks_usec()
		tree.set_meta("gsa_street_dependency_probe_path", probe_path if not probe_path.is_empty() else "none")
		tree.set_meta("gsa_street_dependency_probe_done_us", dependency_done_us)
		if packed == null:
			push_error("Street stage probe could not load scene")
			tree.quit(1)
			return
		var node := packed.instantiate()
		var instantiated_us := Time.get_ticks_usec()
		if node == null or node.scene_file_path != "res://street/street.tscn":
			push_error("Street stage probe could not instantiate exact scene")
			tree.quit(1)
			return
		error = tree.change_scene_to_node(node)
		tree.set_meta("gsa_street_measure_load_us", loaded_us)
		tree.set_meta("gsa_street_measure_instance_us", instantiated_us)
	else:
		error = tree.change_scene_to_file("res://street/street.tscn")
	if measuring:
		if error != OK:
			push_error("Street entry failed during explicit benchmark")
			tree.quit(1)
			return
		tree.set_meta("gsa_street_measure_submit_us", Time.get_ticks_usec())


func _open_story_briefing() -> void:
	if _opening_street:
		return
	_restore_render_loop_mode()
	get_tree().change_scene_to_file("res://campaign/story_briefing.tscn")



func _open_park_sprint() -> void:
	if _opening_street:
		return
	_restore_render_loop_mode()
	get_tree().change_scene_to_file("res://campaign/park_sprint_preview.tscn")
