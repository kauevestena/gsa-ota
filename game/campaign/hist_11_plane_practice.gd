extends Control
## Two published Old Center witnesses. No live scan, save or approval.
const Planes := preload("res://science/hist_11_cloud_planes.gd")
const OFFICE := "res://campaign/hist_11_office_practice.tscn"
const OLD := "final_sector_old_center"
@onready var _page: VBoxContainer = $Center/Content


func _ready() -> void:
	_page.get_node("Examples/Missing").pressed.connect(_show_case.bind(false))
	_page.get_node("Examples/Limit").pressed.connect(_show_case.bind(true))
	_page.get_node("Back").pressed.connect(_leave)
	_page.get_node("Back").grab_focus()
	_show_case(false)


func _show_case(limit: bool) -> void:
	var refs := Planes.patches(OLD)
	var west: PackedFloat64Array = refs[0].center_enu_m
	var east: PackedFloat64Array = refs[1].center_enu_m
	var points: Array
	if limit:
		points = [[west[0], west[1], west[2] + 0.05000562468362934],
			[east[0], east[1], east[2] - 0.05003]]
	else:
		points = [[west[0], west[1], west[2] + 0.05], [west[0], west[1], west[2] - 0.05],
			[east[0] + 1.000001, east[1], east[2]]]
	var report := Planes.review(OLD, points)
	_page.get_node("West").text = _result_line(16, report.patches[0])
	_page.get_node("East").text = _result_line(48, report.patches[1])
	_page.get_node("Outcome").text = ("Recollect the 48 m patch: it has points, but its RMSE exceeds the limit."
		if limit else "Recollect the 48 m patch: the nearby return is outside the box, so there is no RMSE.")


func _result_line(chainage: int, result: Dictionary) -> String:
	if result.sample_count == 0:
		return "%d m patch: no points inside the check box · RMSE unavailable" % chainage
	return "%d m patch: %d %s · RMSE %.5f m · %s" % [
		chainage, result.sample_count, "point" if result.sample_count == 1 else "points",
		result.rmse_m, "pass" if result.passed else "fail"]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(OFFICE)
