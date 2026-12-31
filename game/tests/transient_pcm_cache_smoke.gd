extends SceneTree

const Footsteps = preload("res://street/footstep_audio.gd")
const STEP_SHA := "4a9381f4dc00292a7abfd76d5f456b2944fc2f59978d92a42569d298bb7926ec"
const SHUTTER_SHA := "ea8832bc2f634a9102aa5cba698b4686ac76b8a6b755f03d21ca3ce011ce8d35"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var left := Footsteps.new()
	var right := Footsteps.new()
	root.add_child(left)
	root.add_child(right)
	var waveform := left.stream as AudioStreamWAV
	if waveform == right.stream or not _sound_is_exact(waveform, 5292, STEP_SHA) \
			or not _sound_is_exact(right.stream as AudioStreamWAV, 5292, STEP_SHA):
		_fail("Repeated footsteps must keep separate instances of the original mono one-shot PCM")
		return
	left.landing(true)
	if not is_equal_approx(left.pitch_scale, 1.08) or right.pitch_scale != 1.0 or right.playing:
		_fail("A footstep node must keep its own playback and pitch")
		return
	left.stop()
	left.free()
	right.free()

	var first_wave: AudioStreamWAV
	for visit in 2:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		current_scene.get_node("Center/Content/Street").pressed.emit()
		await scene_changed
		var shutter := current_scene.get_node("StreetSurvey/SurveyShutter") as AudioStreamPlayer
		if visit == 0:
			first_wave = shutter.stream as AudioStreamWAV
		if shutter.playing or (visit > 0 and shutter.stream == first_wave) \
				or not _sound_is_exact(shutter.stream as AudioStreamWAV, 4410, SHUTTER_SHA):
			_fail("Street must get a new instance of the original unstarted shutter one-shot")
			return
	print("GSA_OTA_TRANSIENT_PCM_EXACT_PASS")
	quit()


func _sound_is_exact(wave: AudioStreamWAV, bytes: int, expected: String) -> bool:
	if wave == null or wave.stereo or wave.mix_rate != 22050 or wave.format != AudioStreamWAV.FORMAT_16_BITS \
			or wave.loop_mode != AudioStreamWAV.LOOP_DISABLED or wave.data.size() != bytes:
		return false
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(wave.data)
	return digest.finish().hex_encode() == expected


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
