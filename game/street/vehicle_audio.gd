extends Node

const SurveyCar = preload("res://street/survey_car.gd")
const SAMPLE_RATE := 22050
const SCRUB_FLOOR_DB := -60.0
# Three fixed mono PCM loops (~130 KiB). Only playback nodes change
# pitch and volume; the wave resources themselves are immutable.
static var _waves: Array[AudioStreamWAV] = []

var _scrub := AudioStreamPlayer.new()
var _scrub_gain := 0.0

@onready var _car: SurveyCar = $"../SurveyCar"
@onready var _engine: AudioStreamPlayer = $Engine
@onready var _tires: AudioStreamPlayer = $Tires


func _ready() -> void:
	if _waves.is_empty():
		_waves = _vehicle_waves()
	_engine.stream = _waves[0]
	_tires.stream = _waves[1]
	_scrub.name = "CornerScrub"
	_scrub.volume_db = SCRUB_FLOOR_DB
	_scrub.stream = _waves[2]
	add_child(_scrub)


func _process(delta: float) -> void:
	if not is_inside_tree() or not get_tree().has_meta("private_sim_timing"):
		_private__process(delta)
		return
	var begin := Time.get_ticks_usec()
	_private__process(delta)
	var elapsed := Time.get_ticks_usec() - begin
	var counters: Dictionary = get_tree().get_meta("private_sim_timing")
	var row: Vector2i = counters.get("vehicle_audio.process",Vector2i.ZERO)
	counters["vehicle_audio.process"] = row + Vector2i(1,elapsed)


func _private__process(delta: float) -> void:
	if not _car.occupied:
		if _engine.playing:
			_engine.stop()
			_tires.stop()
			_scrub.stop()
		_scrub_gain = 0.0
		_scrub.volume_db = SCRUB_FLOOR_DB
		return
	var speed := clampf(absf(_car.speed) / SurveyCar.TOP_SPEED, 0.0, 1.0)
	var pedal := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_S)
	var brake := Input.is_physical_key_pressed(KEY_SPACE)
	_engine.pitch_scale = 0.83 + speed * 1.19 + (0.12 if pedal else 0.0)
	_engine.volume_db = lerpf(-25.0, -14.0, speed) + (2.0 if pedal else 0.0)
	_tires.volume_db = linear_to_db(maxf(0.001, speed * (0.26 if brake else 0.13)))
	_tires.pitch_scale = 0.75 + speed * 0.55
	# Couple the sound to actual steering. Holding a blocked steering key,
	# parking, and gentle survey manoeuvres are intentionally quiet.
	var turn_load := smoothstep(3.8, 8.6, absf(_car.speed)) * clampf(_car.steering_yaw_rate, 0.0, 1.0)
	_scrub_gain = move_toward(_scrub_gain, 0.18 * turn_load, delta * 1.6)
	_scrub.volume_db = linear_to_db(maxf(0.001, _scrub_gain))
	_scrub.pitch_scale = 0.82 + 0.42 * speed
	if DisplayServer.get_name() != "headless" and not _engine.playing:
		_engine.play()
		_tires.play()
		_scrub.play()


func _exit_tree() -> void:
	_engine.stop()
	_tires.stop()
	_scrub.stop()


func _vehicle_waves() -> Array[AudioStreamWAV]:
	# Two generated mono 16-bit sample buffers, road first, scrub second.
	# Fall back to the original procedure in source-only builds without it.
	const BANK := "res://street/road_scrub.pcm"
	const LOOP_BYTES := SAMPLE_RATE * 2
	if FileAccess.file_exists(BANK):
		var bytes := FileAccess.get_file_as_bytes(BANK)
		if bytes.size() == LOOP_BYTES * 2:
			return [_engine_loop(), _loop(bytes.slice(0, LOOP_BYTES)), _loop(bytes.slice(LOOP_BYTES))]
	return [_engine_loop(), _road_loop(), _scrub_loop()]


func _engine_loop() -> AudioStreamWAV:
	# All engine frequencies are multiples of 27 Hz. At 22,050 Hz
	# three pulse cycles are exactly 2,450 whole samples, and nine
	# identical PCM periods make the original one-second loop.
	const PERIODS := 9
	var period_frames := roundi(float(SAMPLE_RATE) / PERIODS)
	var period := PackedByteArray()
	period.resize(period_frames * 2)
	for index in period_frames:
		var t := TAU * float(index) / SAMPLE_RATE
		var pulse := 0.5 + 0.5 * cos(t * 27.0)
		var sound := sin(t * 54.0) * 0.53 + sin(t * 108.0) * 0.20 + sin(t * 162.0) * 0.10
		period.encode_s16(index * 2, roundi(sound * (0.42 + pulse * 0.44) * 32767.0))
	var samples := PackedByteArray()
	for n in PERIODS:
		samples.append_array(period)
	return _loop(samples)


func _road_loop() -> AudioStreamWAV:
	var samples := PackedByteArray()
	samples.resize(SAMPLE_RATE * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7205
	var filtered := 0.0
	for index in SAMPLE_RATE:
		filtered = lerpf(filtered, rng.randf_range(-1.0, 1.0), 0.29)
		var ramp := clampf(float(mini(index, SAMPLE_RATE - 1 - index)) / 96.0, 0.0, 1.0)
		samples.encode_s16(index * 2, roundi(filtered * ramp * 32767.0))
	return _loop(samples)


func _scrub_loop() -> AudioStreamWAV:
	var samples := PackedByteArray()
	samples.resize(SAMPLE_RATE * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2406
	var slow_noise := 0.0
	var fast_noise := 0.0
	for index in SAMPLE_RATE:
		var t := TAU * float(index) / SAMPLE_RATE
		var noise := rng.randf_range(-1.0, 1.0)
		slow_noise = lerpf(slow_noise, noise, 0.09)
		fast_noise = lerpf(fast_noise, noise, 0.43)
		var rubber := sin(683.0 * t + 0.75 * sin(7.0 * t))
		var grain := 0.58 + 0.24 * sin(27.0 * t) + 0.14 * cos(39.0 * t)
		var sound := (0.38 * rubber + 0.65 * (fast_noise - slow_noise)) * grain
		var ramp := clampf(float(mini(index, SAMPLE_RATE - 1 - index)) / 96.0, 0.0, 1.0)
		samples.encode_s16(index * 2, roundi(sound * ramp * 32767.0))
	return _loop(samples)


func _loop(samples: PackedByteArray) -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = SAMPLE_RATE
	wave.data = samples
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_end = SAMPLE_RATE
	return wave
