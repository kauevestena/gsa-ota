extends Control

var _opening_street := false
var _street_change_started := false


func _ready() -> void:
	$Center/Content/Street.pressed.connect(_open_street)
	$Center/Content/Street.grab_focus()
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
	if DisplayServer.get_name() != "headless" and RenderingServer.render_loop_enabled:
		$Center/Content/BuildStatus.text = "Opening the Depot Quarter…"
		$Center/Content/Street.disabled = true
		$Center/Content/Ordinary.disabled = true
		$Center/Content/Calm.disabled = true
		# Present a real feedback frame before the renderer's first
		# use of the street materials. Do not suggest numeric progress.
		RenderingServer.frame_post_draw.connect(_finish_open_street, CONNECT_ONE_SHOT)
		# A minimized window can stop presenting frames. Keep the
		# transition live even when the feedback frame is skipped.
		get_tree().create_timer(0.15, true, false, true).timeout.connect(_finish_open_street, CONNECT_ONE_SHOT)
		return
	_finish_open_street()


func _finish_open_street() -> void:
	if _street_change_started or not is_inside_tree():
		return
	_street_change_started = true
	get_tree().change_scene_to_file("res://street/street.tscn")
