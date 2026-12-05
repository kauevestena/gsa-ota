extends Node

const SurveyCar = preload("res://street/survey_car.gd")
const SAMPLE_RATE := 22050

@onready var _car: SurveyCar = $"../SurveyCar"
@onready var _engine: AudioStreamPlayer = $Engine
@onready var _tires: AudioStreamPlayer = $Tires


func _ready() -> void:
	_engine.stream = _engine_loop()
	_tires.stream = _road_loop()


func _process(_delta: float) -> void:
	if not _car.occupied:
		if _engine.playing:
			_engine.stop()
			_tires.stop()
		return
	var speed := clampf(absf(_car.speed) / SurveyCar.TOP_SPEED, 0.0, 1.0)
	var pedal := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_S)
	var brake := Input.is_physical_key_pressed(KEY_SPACE)
	_engine.pitch_scale = 0.83 + speed * 1.19 + (0.12 if pedal else 0.0)
	_engine.volume_db = lerpf(-25.0, -14.0, speed) + (2.0 if pedal else 0.0)
	_tires.volume_db = linear_to_db(maxf(0.001, speed * (0.26 if brake else 0.13)))
	_tires.pitch_scale = 0.75 + speed * 0.55
	if DisplayServer.get_name() != "headless" and not _engine.playing:
		_engine.play()
		_tires.play()


func _exit_tree() -> void:
	_engine.stop()
	_tires.stop()


func _engine_loop() -> AudioStreamWAV:
	var samples := PackedByteArray()
	samples.resize(SAMPLE_RATE * 2)
	for index in SAMPLE_RATE:
		var t := TAU * float(index) / SAMPLE_RATE
		var pulse := 0.5 + 0.5 * cos(t * 27.0)
		var sound := sin(t * 54.0) * 0.53 + sin(t * 108.0) * 0.20 + sin(t * 162.0) * 0.10
		samples.encode_s16(index * 2, roundi(sound * (0.42 + pulse * 0.44) * 32767.0))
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


func _loop(samples: PackedByteArray) -> AudioStreamWAV:
	var wave := AudioStreamWAV.new()
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.mix_rate = SAMPLE_RATE
	wave.data = samples
	wave.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wave.loop_end = SAMPLE_RATE
	return wave
