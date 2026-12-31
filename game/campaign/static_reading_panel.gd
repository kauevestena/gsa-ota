extends Node
## Static field notes and offer boards only. Never let this outlive the page.

const SLEEP_USEC := 2000
var _owns := false
var _saved_usec := 0

func _ready() -> void:
	var args := OS.get_cmdline_args()
	if DisplayServer.get_name() == "headless" or not Engine.get_write_movie_path().is_empty() \
			or "--script" in args or "-s" in args:
		return
	_enable_if_available()


func _enable_if_available() -> void:
	if _owns or OS.low_processor_usage_mode:
		return
	_owns = true
	_saved_usec = OS.low_processor_usage_mode_sleep_usec
	OS.low_processor_usage_mode_sleep_usec = SLEEP_USEC
	OS.low_processor_usage_mode = true


func _exit_tree() -> void:
	if _owns:
		OS.low_processor_usage_mode = false
		OS.low_processor_usage_mode_sleep_usec = _saved_usec
