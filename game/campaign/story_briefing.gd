extends Control

const IDLE_SLEEP_US := 2000

var _owns_idle_mode := false
var _saved_sleep_usec := 0

@onready var _back: Button = $Center/Content/Back


func _ready() -> void:
	_back.pressed.connect(_leave)
	$Center/Content/Recon.pressed.connect(_open_recon)
	$Center/Content/ControlLesson.pressed.connect(_open_control_lesson)
	$Center/Content/RegionalNotes.pressed.connect(_open_regional_notes)
	_back.grab_focus()
	_begin_idle_mode()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file("res://Title.tscn")


func _begin_idle_mode() -> void:
	var args := OS.get_cmdline_args()
	if DisplayServer.get_name() == "headless" or not Engine.get_write_movie_path().is_empty() or \
			"--script" in args or "-s" in args or OS.low_processor_usage_mode:
		return
	_owns_idle_mode = true
	_saved_sleep_usec = OS.low_processor_usage_mode_sleep_usec
	OS.low_processor_usage_mode_sleep_usec = IDLE_SLEEP_US
	OS.low_processor_usage_mode = true


func _exit_tree() -> void:
	if not _owns_idle_mode:
		return
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = _saved_sleep_usec


func _open_recon() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_01_recon.tscn")


func _open_control_lesson() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_01_control_lesson.tscn")


func _open_regional_notes() -> void:
	get_tree().change_scene_to_file("res://campaign/regional_landmark_notes.tscn")
