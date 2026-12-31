extends Control
## A classroom example, not a reader for live sensors, saves or mission evidence.

# Only the East references are from the original authored public marks.
# All measurements and both numbers for the independent check are invented.
const CONTROL_REFERENCES := [500010.0, 500230.0]
const CONTROL_READINGS := [500009.20, 500228.80]
const CHECK_READING := 500118.65
const CHECK_REFERENCE := 500120.0

@onready var _fit: Button = $Center/Content/Actions/Fit
@onready var _check: Button = $Center/Content/Actions/Check
@onready var _fit_note: Label = $Center/Content/FitNote
@onready var _check_note: Label = $Center/Content/CheckNote
var _fitted := false
var _correction_m := 0.0


func _ready() -> void:
	for i in range(CONTROL_REFERENCES.size()):
		var names := ["Name", "Ref", "Reading"]
		var values := ["control_old_center_%02d" % (i + 1), "%.2f" % CONTROL_REFERENCES[i],
			"%.2f" % CONTROL_READINGS[i]]
		for j in range(names.size()):
			$Center/Content/Controls.get_node(names[j] + str(i + 1)).text = values[j]
	_fit.pressed.connect(_fit_controls)
	_check.pressed.connect(_reveal_check)
	$Center/Content/Actions/Back.pressed.connect(_leave)
	_fit.grab_focus()


static func fit_east_m(control_references: Array, control_readings: Array) -> float:
	# This two-control model accepts no withheld check data.
	return ((control_references[0] - control_readings[0])
		+ (control_references[1] - control_readings[1])) / 2.0


static func check_residual_m(correction_m: float, check_reading_m: float, check_reference_m: float) -> float:
	return (check_reading_m + correction_m) - check_reference_m


func _fit_controls() -> void:
	if _fitted:
		return
	_correction_m = fit_east_m(CONTROL_REFERENCES, CONTROL_READINGS)
	_fitted = true
	_fit_note.text = (
		"Fit: mean of (reference − reading) = (%.2f + %.2f) / 2 = %+.2f m.\n"
		+ "Add this offset to move the simulated readings east."
	) % [CONTROL_REFERENCES[0] - CONTROL_READINGS[0],
		CONTROL_REFERENCES[1] - CONTROL_READINGS[1], _correction_m]
	_fit.disabled = true
	_check.disabled = false
	_check.grab_focus()


func _reveal_check() -> void:
	if not _fitted or _check.disabled:
		return
	var predicted := CHECK_READING + _correction_m
	var residual := check_residual_m(_correction_m, CHECK_READING, CHECK_REFERENCE)
	_check_note.text = (
		"Check: %.2f reading + %.2f correction = %.2f m predicted.\n"
		+ "Withheld reference: %.2f m. Residual (predicted − reference): %+.2f m.\n"
		+ "Here the negative sign means the prediction is %.2f m west of the reference."
	) % [CHECK_READING, _correction_m, predicted, CHECK_REFERENCE, residual, absf(residual)]
	_check.disabled = true
	$Center/Content/Actions/Back.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file("res://campaign/story_briefing.tscn")
