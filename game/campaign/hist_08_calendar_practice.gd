extends Control
## Prepared cases. This page does not read or update a mission or live clock.
const BRIEFING := "res://campaign/hist_08_reference_briefing.tscn"
const ACCEPTED := 75600.0
const OFFICE_TIMES := [86400.0, 97200.0, 99000.0, 102600.0, 102601.0]
const LABELS := ["00:00 · Midnight", "03:00 · Target", "03:30 · Half an hour late",
	"04:30 · Last eligible instant", "04:30:01 · One second later"]
@onready var _result: Label = $Center/Content/Result
@onready var _options: OptionButton = $Center/Content/Choices
@onready var _weather: Label = $Center/Content/Weather


static func calendar_window(accepted_s: float, office_s: float) -> Dictionary:
	if not is_finite(accepted_s) or not is_finite(office_s) or accepted_s < 0.0 or office_s < accepted_s:
		return {}
	var elapsed := office_s - accepted_s
	if elapsed > 27000.0:
		return {"elapsed_s": elapsed, "window": "expired", "late_coords_fraction": null}
	var late_hours := maxf(0.0, (elapsed - 21600.0) / 3600.0)
	return {"elapsed_s": elapsed, "window": "late" if late_hours > 0.0 else "on_time",
		"late_coords_fraction": late_hours * 0.05}


# These return prepared reference values only. No world weather or live clock.
static func setup_weather(before_s: float) -> Dictionary:
	if not is_finite(before_s) or before_s < 0.0:
		return {}
	var wait := fposmod(ACCEPTED - fposmod(before_s, 86400.0), 86400.0)
	return {"accepted_s": before_s + wait, "raining": true, "intensity": 0.8}


static func manual_weather(mission: String, active: bool, now_s: float, expires_s: float,
		is_raining: bool, intensity: float) -> Dictionary:
	if not is_finite(now_s) or not is_finite(expires_s) or now_s < 0.0 or expires_s < 0.0 \
			or not is_finite(intensity) or intensity < 0.0 or intensity > 1.0:
		return {}
	var locked := mission == "HIST-08" and active and now_s <= expires_s
	if locked:
		return {"locked": true, "raining": is_raining, "intensity": intensity}
	return {"locked": false, "raining": not is_raining, "intensity": 0.0 if is_raining else 0.75}


func _ready() -> void:
	for title: String in LABELS:
		_options.add_item(title)
	_options.item_selected.connect(_show_example)
	_options.grab_focus()
	_show_example(0)
	$Center/Content/Back.pressed.connect(_leave)


func _show_example(index: int) -> void:
	var report := calendar_window(ACCEPTED, OFFICE_TIMES[index])
	var toggle := manual_weather("HIST-08", true, OFFICE_TIMES[index], ACCEPTED + 27000.0, true, 0.8)
	_weather.text = ("The manual rain switch stays locked while the commission is active."
		if toggle.locked else "The manual rain switch is unlocked, but it cannot reopen delivery.")
	match report.window:
		"expired":
			_result.text = "Expired. This Office attempt is strictly after 04:30."
		"late":
			_result.text = "Still in the window. %.1f%% late reduction in Coords, not XP." % (report.late_coords_fraction * 100.0)
		_:
			_result.text = ("Three hours since acceptance at 21:00. Midnight does not restart the clock."
				if report.elapsed_s == 10800.0 else "On time at the 03:00 target. No late reduction in Coords.")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()


func _leave() -> void:
	get_tree().change_scene_to_file(BRIEFING)
