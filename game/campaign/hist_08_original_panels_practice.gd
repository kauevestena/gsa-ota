extends "res://campaign/regional_landmark_notes.gd"
const Panels := preload("res://science/hist08_rain_office_panels.gd")
const ZERO := [0.0, 0.0, 0.0, 0.0, 0.0]
const HIGH := [0.07, 0.07, 0.07, 0.07, 0.07]
const LOW := [-0.07, -0.07, -0.07, -0.07, -0.07]
const OFFSET := [0.25, 0.25, 0.25, 0.25, 0.25]


func _ready() -> void:
	super._ready()
	var choices: OptionButton = $Center/Content/Choices
	choices.item_selected.connect(_compare)
	choices.grab_focus()
	_compare(0)


func _compare(index: int) -> void:
	var examples := [[OFFSET, OFFSET, OFFSET], [HIGH, LOW, HIGH], [ZERO, ZERO, [0.0, 0.0, 0.0]]]
	if index < 0 or index >= examples.size():
		return
	var report := Panels.review(Panels.prepared_example(examples[index]))
	var shown := "%d / %d / %d" % report.plane_counts
	$Center/Content/Result.text = "Hits per panel: %s\nAbsolute plane RMSE (worst): %s\nRelative height-difference RMSE: %s" % [
		shown, _metric(report.worst_plane_rmse_m, report.absolute_status),
		_metric(report.relative_rmse_m, report.relative_status)]
	$Center/Content/Explanation.text = [
		"The same +25 cm shift cancels when you subtract adjacent panel heights. The absolute check still catches it.",
		"Alternating offsets stay within 7 cm of each panel, but each adjacent height difference is off by 14 cm.",
		"Three hits constrain the last plane, but its height estimate needs five. The second relative pair is missing."][index]


func _metric(value: Variant, state: String) -> String:
	if value == null:
		return "Insufficient data"
	return "%.2f m · %s" % [value, "PASS" if state == "passed" else "FAIL"]
