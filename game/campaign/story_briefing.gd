extends Control

const IDLE_SLEEP_US := 2000

var _owns_idle_mode := false
var _saved_sleep_usec := 0

@onready var _back: Button = $Center/Content/Back
@onready var _status: Label = $Center/Content/Status
@onready var _scout_loading: Label = $Center/Content/Status/ScoutLoading


func _ready() -> void:
	_back.pressed.connect(_leave)
	$Center/Content/CampaignIntro.pressed.connect(_open_campaign_intro)
	$Center/Content/Recon.pressed.connect(_open_recon)
	$Center/Content/ControlLesson.pressed.connect(_open_control_lesson)
	$Center/Content/StoryExamples/FacadeDialogue.pressed.connect(_open_facade_dialogue)
	$Center/Content/ReferenceOptions/RegionalNotes.pressed.connect(_open_regional_notes)
	$Center/Content/ReferenceOptions/UniversityOffers.pressed.connect(_open_university_offers)
	$Center/Content/ReferenceOptions/ProjectionCards.pressed.connect(_open_projection_cards)
	$Center/Content/ReferenceOptions/Geopedia.pressed.connect(_open_geopedia)
	$Center/Content/StoryExamples/SignsBriefing.pressed.connect(_open_signs_briefing)
	$Center/Content/StoryExamples/GoldenEggPractice.pressed.connect(_open_golden_egg_practice)
	$Center/Content/StoryExamples/GimbalinaPractice.pressed.connect(_open_gimbalina_practice)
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
	if DisplayServer.get_name() != "headless" and Engine.get_write_movie_path().is_empty() \
			and RenderingServer.render_loop_enabled and get_window().mode != Window.MODE_MINIMIZED:
		_status.self_modulate.a = 0.0
		_scout_loading.self_modulate.a = 1.0
		# Present the already-laid-out notice before loading the scene.
		# This submits a canvas redraw without ticking gameplay or audio.
		RenderingServer.force_draw(true, 0.0)
	if get_tree().change_scene_to_file("res://campaign/hist_01_recon.tscn") != OK:
		_status.self_modulate.a = 1.0
		_scout_loading.self_modulate.a = 0.0


func _open_control_lesson() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_01_control_lesson.tscn")


func _open_facade_dialogue() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_01_original_briefing.tscn")


func _open_regional_notes() -> void:
	get_tree().change_scene_to_file("res://campaign/regional_landmark_notes.tscn")


func _open_university_offers() -> void:
	get_tree().change_scene_to_file("res://campaign/university_offer_board.tscn")


func _open_projection_cards() -> void:
	get_tree().change_scene_to_file("res://campaign/story_projection_cards.tscn")


func _open_geopedia() -> void:
	get_tree().change_scene_to_file("res://campaign/story_geopedia.tscn")


func _open_signs_briefing() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_04_reference_briefing.tscn")


func _open_golden_egg_practice() -> void:
	get_tree().change_scene_to_file("res://campaign/golden_egg_practice.tscn")


func _open_gimbalina_practice() -> void:
	get_tree().change_scene_to_file("res://campaign/gimbalina_practice.tscn")


func _open_campaign_intro() -> void:
	get_tree().change_scene_to_file("res://campaign/campaign_intro.tscn")
