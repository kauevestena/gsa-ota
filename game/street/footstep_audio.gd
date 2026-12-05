extends AudioStreamPlayer3D

const STEP_LENGTH := 0.64
const SAMPLE_RATE := 22050

var _travel := 0.0
var _left := false


func _ready() -> void:
	stream = _make_step()
	volume_db = -14.0
	max_distance = 14.0
	unit_size = 3.0


func walk(distance: float) -> void:
	_travel += distance
	if _travel >= STEP_LENGTH:
		_travel = fmod(_travel, STEP_LENGTH)
		pitch_scale = 1.08 if _left else 0.93
		_left = not _left
		play()


func reset_stride() -> void:
	_travel = 0.0


func _make_step() -> AudioStreamWAV:
	var count := roundi(SAMPLE_RATE * 0.12)
	var samples := PackedByteArray()
	samples.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4387
	var grit := 0.0
	for index in count:
		var t := float(index) / SAMPLE_RATE
		var attack := minf(1.0, t * 240.0)
		grit = lerpf(grit, rng.randf_range(-1.0, 1.0), 0.33)
		var heel := sin(TAU * 88.0 * t) * exp(-t * 65.0) * 0.56
		var scuff := grit * exp(-t * 37.0) * 0.75
		samples.encode_s16(index * 2, roundi((heel + scuff) * attack * 26000.0))
	var step := AudioStreamWAV.new()
	step.format = AudioStreamWAV.FORMAT_16_BITS
	step.mix_rate = SAMPLE_RATE
	step.data = samples
	return step
