extends "res://campaign/regional_landmark_notes.gd"
const Density := preload("res://science/hist08_rain_office_density.gd")

var _results: Dictionary[int, Dictionary] = {}


func _ready() -> void:
	super._ready()
	var choices: OptionButton = $Center/Content/Choices
	choices.item_selected.connect(_compare)
	choices.grab_focus()
	_compare(0)


func _compare(index: int) -> void:
	if index < 0 or index > 2:
		return
	if not _results.has(index):
		var filled: int = [270, 269, 300][index]
		var count: int = [20, 23, 20][index]
		_results[index] = Density.review(Density.prepared_example(filled, count))
	var result: Dictionary = _results[index]
	$Center/Content/Result.text = "Coverage: %d / %d squares (%.2f%%) · %s\nMean density: %d / %.0f m² = %.3f pts/m² · %s" % [
		result.covered, result.useful_cells, result.coverage * 100,
		"PASS" if result.coverage_pass else "FAIL",
		result.unique, result.useful_area_m2, result.mean_density,
		"PASS" if result.mean_density_pass else "FAIL"]
	$Center/Content/Explanation.text = [
		"The 30 empty squares still count toward total area, pulling mean density below 5.",
		"Extra points in already covered squares raise the mean but do not fill the gaps.",
		"Even distribution passes both tests. Check-panel accuracy is a separate review."][index]
