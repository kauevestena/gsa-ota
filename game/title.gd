extends Control

var _loading_status: Label
var _opening_street := false


func _ready() -> void:
	$Center/Content/Street.pressed.connect(_open_street)
	$Center/Content/Street.grab_focus()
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
		get_tree().quit()
	elif OS.get_cmdline_user_args().has("--boot-street-smoke"):
		if OS.get_cmdline_user_args().has("--verify-torso-bank"):
			load("res://street/street_torso_bank.gd").begin_boot_probe()
		if OS.get_cmdline_user_args().has("--verify-headwear-bank"):
			load("res://street/street_headwear_bank.gd").begin_boot_probe()
		_open_street.call_deferred()


func _start(profile: String) -> void:
	if _opening_street:
		return
	get_tree().set_meta("survey_profile", profile)
	get_tree().change_scene_to_file("res://training/training.tscn")


func _open_street() -> void:
	if _opening_street:
		return
	_opening_street = true
	if (is_instance_valid(_loading_status) and RenderingServer.render_loop_enabled
			and get_window().mode != Window.MODE_MINIMIZED):
		var status: Label = $Center/Content/BuildStatus
		status.self_modulate.a = 0.0
		_loading_status.self_modulate.a = 1.0
		# Present only submitted canvas changes, without advancing physics
		# or the global MovieWriter/audio block timeline.
		RenderingServer.force_draw(true, 0.0)
	get_tree().change_scene_to_file("res://street/street.tscn")
