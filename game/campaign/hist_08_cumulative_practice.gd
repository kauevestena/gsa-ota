extends "res://campaign/regional_landmark_notes.gd"
const Review := preload("res://science/hist08_cumulative_office.gd")
const BATCHES := [[], ["west"], ["west"], ["west", "middle", "east"], ["west", "middle", "east"]]
const EXPLANATION := [
	"Pending evidence never enters an Office report.",
	"Only the west batch counts. It covers half the pavement cells.",
	"The report is unchanged: the middle batch is still on the vehicle.",
	"The cloud meets the measurement checks, but the original contract still requires the rain filter.",
	"The filter drops one isolated return. The same protected copies are used, and the prepared report is eligible for settlement.",
]
var _reports := {}


func _ready() -> void:
	super._ready()
	var choices: OptionButton = $Center/Content/Choices
	choices.item_selected.connect(_compare)
	choices.grab_focus()
	_compare(0)


func _compare(index: int) -> void:
	if index < 0 or index >= BATCHES.size():
		return
	var cache := 1 if index == 2 else index
	if not _reports.has(cache):
		_reports[cache] = Review.review(Review.prepared(BATCHES[index]), BATCHES[index].size(), index != 3).witness
	var row: Array = _reports[cache]
	var output: Label = $Center/Content/Result
	if index == 0:
		output.text = "No protected evidence. No Office report."
	else:
		output.text = "Raw: %d · Recipe removed: %d · In pavement: %d\nCovered cells: %d / 300 · Geometry: %s · Report: %s" % [
			row[0], row[1], row[2], row[3], "PASS" if row[4] else "FAIL", "ELIGIBLE" if row[5] else "NOT ELIGIBLE"]
	$Center/Content/Explanation.text = EXPLANATION[index]
