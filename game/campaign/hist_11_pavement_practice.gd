extends Control
## Prepared practice only: use real Office pavement rules without a survey save.
const Prepared := preload("res://campaign/hist_11_pavement_practice_data.gd")
const Replay := preload("res://science/hist_11_pavement_replay.gd")
const FIXTURE := "res://campaign/hist_11_pavement_practice_inputs.json"
const OFFICE := "res://campaign/hist_11_office_practice.tscn"
@onready var _page: VBoxContainer = $Center/Content
var _fixture: Variant


func _ready() -> void:
	_fixture = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	_page.get_node("Examples/Centre").pressed.connect(_show_case.bind(0))
	_page.get_node("Examples/Wide").pressed.connect(_show_case.bind(1))
	_page.get_node("Back").pressed.connect(_leave)
	_page.get_node("Back").grab_focus()
	_show_case(0)


func _show_case(index: int) -> void:
	if not _fixture is Dictionary or _fixture.get("suite") != "hist-11-sector-pavement-replay/0.1.0":
		_page.get_node("Verdict").text = "The prepared Office examples are unavailable."
		return
	var source := Prepared.rows(_fixture, _fixture.cases[index])
	var report := Replay.review(_fixture.sector, source.lidar, source.cameras)
	var qc: Dictionary = report.quality
	_page.get_node("Verdict").text = "%d returns · %d/%d stations (%.3f%%) · Pavement %s" % [
		source.lidar.size(), qc.covered, _fixture.sector.section_count, qc.coverage * 100.0,
		"passes" if qc.passes else "fails"]
	var gap_labels := PackedStringArray()
	for station: int in report.support_gaps:
		gap_labels.append("%d–%d m" % [station, station + 1])
	_page.get_node("Recollect").text = "Recollect: " + ", ".join(gap_labels)
	_page.get_node("Outcome").text = ("The 55–56 m station still has returns across the road, but none in the centre strip."
		if report.support_gaps.has(55) else "The 55–56 m station has usable centre-strip LiDAR and camera evidence.")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(OFFICE)
