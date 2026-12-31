extends "res://campaign/regional_landmark_notes.gd"
## Read-only Office comparison of the exact shared measured slice.
const Replay := preload("res://science/hist08_rain_polar_replay.gd")
const SOURCE := "res://campaign/hist_08_original_polar_demo.json"

var _slice: Dictionary = {}


func _ready() -> void:
	super._ready()
	var inputs: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if inputs is Dictionary and inputs.get("suite") == "hist-08-original-polar-office/0.1.0":
		_slice = inputs.slice
	var off: Button = $Center/Content/Recipes/Off
	var on: Button = $Center/Content/Recipes/On
	off.pressed.connect(_set_recipe.bind(false))
	on.pressed.connect(_set_recipe.bind(true))
	off.grab_focus()
	_set_recipe(false)


func _set_recipe(filtered: bool) -> void:
	var outcome := Replay.replay(_slice,filtered)
	var result: Label = $Center/Content/Result
	if outcome.is_empty() or outcome.report.is_empty():
		result.text = "Recorded returns could not be reviewed."
		return
	var report: Dictionary = outcome.report
	var found := PackedStringArray()
	for i in outcome.samples.size():
		if str(outcome.samples[i].id) in report.derived_ids:
			found.append(String.chr(65+i))
	result.text = "Recipe %s → original Office crop\nRoad points: %s · %d removed by recipe · %d clipped afterward" % [
		"on" if filtered else "off", ", ".join(found), report.removed_by_recipe,
		report.retained_ids.size()-report.derived_ids.size()]
	$Center/Content/Explanation.text = (
		"A stays: dim neighbors B and C supported it before either filter or crop. Bright G lacked nearby support."
		if filtered else
		"B and C were measured outside the Office crop. Bright G is still present because the recipe is off.")
