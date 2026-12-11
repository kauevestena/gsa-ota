extends Control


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
	get_tree().set_meta("survey_profile", profile)
	get_tree().change_scene_to_file("res://training/training.tscn")


func _open_street() -> void:
	get_tree().change_scene_to_file("res://street/street.tscn")
