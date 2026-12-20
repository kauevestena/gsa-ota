extends RefCounted
## Flat, contact-free bicycle preview. No campaign state, collisions, credits,
## persistence or player input APIs. The caller supplies a positive physics tick.

const Score = preload("res://campaign/park_sprint.gd")
const GRID_EAST := -7.0
const COURSE_MULTIPLIER := 1.9
const MAX_SPEED := 6.0 * COURSE_MULTIPLIER
const ACCEL := 6.0 * COURSE_MULTIPLIER
const BRAKE := 10.0 * COURSE_MULTIPLIER
const TURN_RATE := 2.8

var _pose: Array[float] = [GRID_EAST, 0.0, 0.0, 0.0]
var _score := Score.new()
var _bank := 0.0
var _phase := 0.0


static func advance(pose: Array, input: Array, dt: float, grip := 1.0) -> Array[float]:
	var speed: float = pose[3]
	var authority := 0.45 + 0.55 * minf(1.0, absf(speed) / 0.5)
	var heading := fposmod(pose[2] + input[2] * TURN_RATE * grip * authority * dt + PI, TAU) - PI
	if input[1] > 0.0:
		speed = move_toward(speed, 0.0, BRAKE * grip * input[1] * dt)
	elif absf(input[0]) > 1e-6:
		speed = clampf(speed + ACCEL * grip * input[0] * dt, -0.5 * MAX_SPEED, MAX_SPEED)
	else:
		speed = move_toward(speed, 0.0, BRAKE * 0.45 * dt)
	return [pose[0] + cos(heading) * speed * dt, pose[1] + sin(heading) * speed * dt, heading, speed]


func tick(dt: float, throttle: float, brake: float, steer: float) -> void:
	var state: String = _score.summary().state
	if state != "ready" and state != "riding":
		return
	var next := advance(_pose, [clampf(throttle, -1.0, 1.0), clampf(brake, 0.0, 1.0),
		clampf(steer, -1.0, 1.0)], dt)
	var pitch := clampf((_pose[3] - next[3]) * 0.04, -0.14, 0.14)
	_bank = Score.body_roll("bicycle", state == "riding", _pose[2], next[2], dt,
		next[3], clampf(steer, -1.0, 1.0), _bank)
	var attitude := Score.head_attitude(0.0, _phase, dt, pitch, _bank)
	_phase = attitude[2]
	_score.step(dt, _pose, next, "bicycle", rad_to_deg(attitude[0]), rad_to_deg(attitude[1]), false)
	_pose = next


func pose() -> Array[float]:
	return _pose.duplicate()


func score() -> Dictionary:
	return _score.summary()


func missed_gate() -> Dictionary:
	return _score.missed_gate()


func bank() -> float:
	return _bank
