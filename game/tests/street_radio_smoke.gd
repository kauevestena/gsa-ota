extends "res://tests/drive_loop_smoke.gd"
## Exercise actual Depot title/boarding input, packaged music and user overrides.
## The runtime uses an isolated user directory; no human listening claim.


func _tap(code: Key) -> void:
	_key(code, true)
	await physics_frame
	_key(code, false)
	await physics_frame


func _run() -> void:
	# Probe a missing station and a malformed local file without generating audio.
	var path := "user://radio/"
	var slot := "user://depot-quarter-survey.json"
	if FileAccess.file_exists(slot):
		_fail("Radio smoke requires a fresh survey save slot")
		return
	const Job = preload("res://training/facade_job.gd")
	if Job.Save.write_slot(slot, Job.Contract.new(), 0) != OK:
		_fail("Unable to stage a disposable empty survey save")
		return
	if FileAccess.file_exists(path + "geodesia.ogg") or FileAccess.file_exists(path + "multicaminho.ogg") or FileAccess.file_exists(path + "onda.ogg"):
		_fail("Radio smoke requires fresh disposable user data")
		return
	DirAccess.make_dir_recursive_absolute(path)
	var invalid := FileAccess.open(path + "multicaminho.ogg", FileAccess.WRITE)
	invalid.store_string("Not an Ogg Vorbis recording. Invalid fixture only.")
	invalid.close()
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var radio := current_scene.get_node("StreetRadio")
	var car: SurveyCar = current_scene.get_node("SurveyCar")
	var survey := current_scene.get_node("StreetSurvey")
	await _tap(KEY_J)
	await _tap(KEY_BRACKETRIGHT)
	if radio.station != 0 or radio.music_volume != 45 or radio._notice.visible:
		_fail("Radio changed while on foot")
		return
	await _tap(KEY_E)
	if not await BoardingWait.until_seated(self, car):
		_fail("Unable to board normally")
		return
	await _tap(KEY_F)
	if not FileAccess.file_exists(slot) or survey._job == null:
		_fail("Normal F survey input not accepted")
		return
	var saved := FileAccess.get_file_as_bytes(slot)
	var keys := ["radio.station.geodesia", "radio.station.multicaminho", "radio.station.onda"]
	var durations := [71.111111, 0.0, 89.302313]
	for index in keys.size():
		await _tap(KEY_J)
		if radio.station_key() != keys[index] or not radio._notice.visible:
			return _fail("Station order changed")
		if index == 1:
			if radio._player.playing or radio._player.stream != null:
				return _fail("An invalid user override silently substituted packaged music")
		elif not radio._player.playing or radio._player.stream == null \
				or absf(radio._player.stream.get_length()-durations[index]) > 0.05:
			return _fail("Packaged station did not decode and play")
	# Missing override is not itself an audio recording; reject directly.
	if radio._local_track(path + "missing.ogg") != null:
		return _fail("Missing override decoded")

	var echo := InputEventKey.new()
	echo.keycode = KEY_J
	echo.physical_keycode = KEY_J
	echo.pressed = true
	echo.echo = true
	Input.parse_input_event(echo)
	Input.flush_buffered_events()
	await physics_frame
	if radio.station_key() != "radio.station.onda":
		_fail("Held radio key changed station")
		return
	await _tap(KEY_J)
	if radio.station_key() != "radio.station.off" or radio._player.playing:
		_fail("Off did not stop playback")
		return
	for i in 25:
		await _tap(KEY_BRACKETLEFT)
	if radio.music_volume != 0:
		_fail("Music volume did not clamp at zero")
		return
	for i in 25:
		await _tap(KEY_BRACKETRIGHT)
	if radio.music_volume != 100:
		_fail("Music volume did not clamp at 100")
		return
	# Distinct valid override: a local copy of Carrier Wave intentionally
	# replaces the Geodesy station for this disposable test.
	var override := FileAccess.open(path + "geodesia.ogg", FileAccess.WRITE)
	var source := FileAccess.get_file_as_bytes("res://radio/onda.ogg")
	if override == null or source.is_empty() or not override.store_buffer(source):
		return _fail("Cannot stage a valid local override")
	override.close()
	await _tap(KEY_J)
	if not radio._player.playing or absf(radio._player.stream.get_length()-89.302313)>0.05:
		return _fail("Valid user override did not take precedence")
	await _tap(KEY_E)
	for frame in 150:
		await physics_frame
	if car.occupied or radio.station != 0 or radio._notice.visible or radio._player.playing:
		_fail("Radio did not stop and hide when leaving the car")
		return
	if FileAccess.get_file_as_bytes(slot) != saved:
		_fail("Radio modified the street survey save")
		return
	_key(KEY_ESCAPE, true)
	await scene_changed
	_key(KEY_ESCAPE, false)
	DirAccess.remove_absolute(slot)
	DirAccess.remove_absolute(path + "multicaminho.ogg")
	DirAccess.remove_absolute(path + "geodesia.ogg")
	DirAccess.remove_absolute(path)
	print("GSA_OTA_STREET_RADIO_PACK_SELECTION_PASS 3")
	print("GSA_OTA_STREET_RADIO_PASS")
	quit()
