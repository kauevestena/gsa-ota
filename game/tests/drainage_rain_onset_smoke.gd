extends SceneTree

const Onset = preload("res://science/drainage_rain_onset.gd")
# Byte-for-byte shared witness, same source version used by the MTA adapter:
# https://github.com/kauevestena/gsa-spec/blob/9cfa6c2fd6d64d14828d7395bf4407a681578871/fixtures/hist-02-rain-onset/cases.json
const CASES := "res://tests/fixtures/hist_02_original_rain_onset.json"


func _initialize() -> void:
	var fixture: Variant = JSON.parse_string(FileAccess.get_file_as_string(CASES))
	if not fixture is Dictionary or fixture.get("contract") != "hist-02-original-rain-onset" \
			or not fixture.get("cases") is Array or fixture.cases.size() != 11:
		_fail("Missing the 11 original rain-onset witnesses.")
		return
	for row: Dictionary in fixture.cases:
		if not row.get("starts_rain") is bool or Onset.starts_rain(row) != row.starts_rain:
			_fail("Drainage rain boundary differs from fixture " + str(row.get("id")))
			return
	var at_onset: Dictionary = fixture.cases[1]
	var malformed: Array[Array] = [["active", 1], ["already_raining", null],
		["accepted_game_seconds", -1], ["current_game_seconds", "90000"],
		["current_game_seconds", INF], ["current_game_seconds", NAN],
		["current_game_seconds", 3600], ["expiry_game_seconds", 0]]
	for witness: Array in malformed:
		var invalid := at_onset.duplicate(true)
		invalid[witness[0]] = witness[1]
		if Onset.starts_rain(invalid):
			_fail("An invalid calendar snapshot must not start rain.")
			return
	print("GSA_OTA_HIST02_ORIGINAL_RAIN_ONSET_PASS 11")
	quit(0)


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
