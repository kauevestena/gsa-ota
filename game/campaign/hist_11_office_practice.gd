extends Control
## Arnaldo's read-only prepared examples, not a campaign state machine.
const Review := preload("res://science/hist_11_sector_review.gd")
const BRIEF := "res://campaign/hist_11_reference_briefing.tscn"
@onready var _page: VBoxContainer = $Center/Content


func _ready() -> void:
	_page.get_node("Examples/Duplicate").pressed.connect(_show_example.bind(0))
	_page.get_node("Examples/Pavement").pressed.connect(_show_example.bind(1))
	_page.get_node("Examples/AllPass").pressed.connect(_show_example.bind(2))
	_page.get_node("Examples/Pending").pressed.connect(_show_example.bind(3))
	_page.get_node("Back").pressed.connect(_leave)
	_page.get_node("GridPractice").pressed.connect(_open_grid)
	_page.get_node("PlanePractice").pressed.connect(_open_planes)
	_page.get_node("PavementPractice").pressed.connect(_open_pavement)
	_page.get_node("DeadlinePractice").pressed.connect(_open_deadline)
	_page.get_node("RollupPractice").pressed.connect(_open_rollup)
	_page.get_node("Back").grab_focus()
	_show_example(0)


func _show_example(example: int) -> void:
	if example == 3:
		_page.get_node("Counts").text = "Four protected sector uploads · 12 new Old Center returns still in the van"
		_page.get_node("Rows").text = "Point cloud and pavement review have not started.\nThe earlier uploads are unchanged."
		_page.get_node("Outcome").text = "Arnaldo: Upload the new returns at the matching Old Center pad before requesting Office delivery."
		return
	var batches: Array = []
	var quality: Array = []
	for i in Review.SECTORS.size():
		var sector: String = Review.SECTORS[i]
		var tag: String = Review.SECTORS[0] if example == 0 and i == 3 else sector
		batches.append({"sector_id": tag, "lidar_slice_count": 1})
		quality.append({"id": sector, "cloud_pass": true, "pavement_pass": example != 1 or i != 3})
	var report := Review.review(batches, quality)
	_page.get_node("Counts").text = "Four protected batches · %d/4 sectors uploaded · %d/4 passed both reviews" % [
		report.uploaded_ids.size(), report.passed_ids.size()]
	var results := PackedStringArray()
	for row: Dictionary in report.sectors:
		var verdict: String = {
			"missing_upload": "no protected upload",
			"pavement_review": "cloud passed, pavement profile did not",
			"": "both passed",
		}.get(row.reason, "review incomplete")
		results.append(row.title + ": " + verdict)
	_page.get_node("Rows").text = "\n".join(results)
	_page.get_node("Outcome").text = ("All sectors pass this practice review."
		if report.passed else "The Office cannot approve this set of evidence.")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BRIEF)


func _open_grid() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_11_grid_practice.tscn")


func _open_planes() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_11_plane_practice.tscn")


func _open_pavement() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_11_pavement_practice.tscn")


func _open_deadline() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_11_calendar_practice.tscn")


func _open_rollup() -> void:
	get_tree().change_scene_to_file("res://campaign/hist_11_rollup_practice.tscn")
