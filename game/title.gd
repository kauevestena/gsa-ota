extends Control


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--boot-smoke"):
		if $Center/Content/GameTitle.text != "GSA OTA":
			get_tree().quit(1)
			return
		print("GSA_OTA_TITLE_READY")
		get_tree().quit()
