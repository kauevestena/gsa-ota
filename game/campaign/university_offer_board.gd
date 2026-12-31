extends Control
## Pinned original examples, for planning only. No campaign services or saves.
const PRACTICE := "res://campaign/university_control_practice.tscn"
const RELATIVE := "res://campaign/hist_03_relative_practice.tscn"
const BRIEFING := "res://campaign/story_briefing.tscn"
# Original GSA bb4b6fc (MVP generator); gsa-spec c364616 fixture
# proc-calcadas-offers/0.2.0. One row per distinct target set, not a seed generator.
const OFFERS := [
	[2, "A", 1, "01, 02, 04"],
	[3, "B", 0, "05, 07, 08"],
	[7, "B", 0, "05, 06, 07, 08"],
	[8, "A", 1, "01, 02, 03, 04"],
	[1, "B", 0, "06, 07, 08"],
	[5, "B", 0, "05, 06, 08"],
	[17, "B", 0, "05, 06, 07"],
	[14, "A", 1, "01, 03, 04"],
	[32, "A", 1, "02, 03, 04"],
	[62, "A", 1, "01, 02, 03"],
]

var _platform := 0
var _index := 0
@onready var _card := $Center/Content


func _ready() -> void:
	_card.get_node("Options/Handcart").pressed.connect(_select_platform.bind(0))
	_card.get_node("Options/Bicycle").pressed.connect(_select_platform.bind(1))
	_card.get_node("Options/NextOffer").pressed.connect(_next_example)
	_card.get_node("Practice").pressed.connect(_practice)
	_card.get_node("RelativePractice").pressed.connect(_relative_practice)
	_card.get_node("Back").pressed.connect(_leave)
	_card.get_node("Back").grab_focus()
	_show_offer()


func _select_platform(value: int) -> void:
	_platform = value
	_show_offer()


func _next_example() -> void:
	_index = (_index + 1) % OFFERS.size()
	_show_offer()


func _show_offer() -> void:
	var row: Array = OFFERS[_index]
	_card.get_node("Options/NextOffer").text = "Next example (%d/%d)" % [_index + 1, OFFERS.size()]
	var required := "handcart" if int(row[2]) == 0 else "bicycle"
	var platform := "Handcart" if _platform == 0 else "Bicycle"
	_card.get_node("Offer").text = "Example seed %d · Loop %s · Minimum: %s" % [row[0], row[1], required]
	_card.get_node("Targets").text = "Survey segments: %s" % row[3]
	var verdict := "fits this platform's level" if _platform >= int(row[2]) else "cannot take this offer; use its minimum platform"
	_card.get_node("Eligibility").text = "%s: %s." % [platform, verdict]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BRIEFING)


func _practice() -> void:
	get_tree().change_scene_to_file(PRACTICE)


func _relative_practice() -> void:
	get_tree().change_scene_to_file(RELATIVE)
