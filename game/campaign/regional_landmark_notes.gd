extends Control
# Read-only campaign reference. Never opens a job, reads a save, or awards a visit.

const BRIEFINGS := {
	"CoordinateArchive": "res://campaign/collectible_coordinate_archive.tscn",
	"LandmarkDrill": "res://campaign/landmark_occupation_drill.tscn",
	"BusBriefing": "res://campaign/hist_05_reference_briefing.tscn",
	"BusLayout": "res://campaign/hist_05_reference_layout.tscn",
	"TunnelBriefing": "res://campaign/hist_06_reference_briefing.tscn",
	"RainBriefing": "res://campaign/hist_08_reference_briefing.tscn",
	"RainLayout": "res://campaign/hist_08_reference_layout.tscn",
	"RainDensity": "res://campaign/hist_08_original_density_practice.tscn",
	"RainPanels": "res://campaign/hist_08_original_panels_practice.tscn",
	"RainCumulative": "res://campaign/hist_08_cumulative_practice.tscn",
	"RainPolar": "res://campaign/hist_08_original_polar_practice.tscn",
	"RainRanges": "res://campaign/hist_08_range_practice.tscn",
	"RainDeadline": "res://campaign/hist_08_calendar_practice.tscn",
	"RainFilter": "res://campaign/hist_08_filter_practice.tscn",
	"SerraPractice": "res://campaign/hist_09_serra_practice.tscn",
	"WorksPractice": "res://campaign/hist_10_works_practice.tscn",
	"FinaleBriefing": "res://campaign/hist_11_reference_briefing.tscn",
	"FinalePad": "res://campaign/hist_11_pad_practice.tscn",
	"FinaleOffice": "res://campaign/hist_11_office_practice.tscn",
	"FinalePointView": "res://campaign/hist_11_point_view_practice.tscn",
	"ViaductForm": "res://campaign/hist_07_viaduct_height_form.tscn",
	"ViaductPanels": "res://campaign/hist_07_viaduct_panel_lesson.tscn",
}
@export_file("*.tscn") var back_path := "res://campaign/story_briefing.tscn"


func _ready() -> void:
	var back: Button = $Center/Content/Back
	back.pressed.connect(_leave)
	back.grab_focus()
	for button_name: String in BRIEFINGS:
		var briefing: Button = $Center/Content.find_child(button_name, true, false) as Button
		if briefing != null:
			briefing.pressed.connect(_open_briefing.bind(BRIEFINGS[button_name]))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(back_path)


func _open_briefing(path: String) -> void:
	get_tree().change_scene_to_file(path)
