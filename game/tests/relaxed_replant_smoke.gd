extends "res://tests/drive_loop_smoke.gd"
const Walker = preload("res://street/walker.gd")
# Local exact baseline peaks for the six engaged cases were 0.419–0.500 m.
# Bounds are per footfall phase; switching to a faster stock gait cannot pass.
const CASES := [
	[KEY_W, KEY_S, 53, 0.390, true], [KEY_W, KEY_S, 71, 0.256, true],
	[KEY_D, KEY_A, 53, 0.390, true], [KEY_D, KEY_A, 71, 0.256, true],
	[KEY_S, KEY_W, 53, 0.261, true], [KEY_S, KEY_W, 71, 0.380, true],
	[KEY_A, KEY_D, 53, 0.201, false], [KEY_A, KEY_D, 71, 0.240, false],
]


func _run() -> void:
	for c: Array in CASES:
		if not await _check_turn(c[0], c[1], c[2], c[3], c[4]):
			return
	print("GSA_OTA_RELAXED_REPLANT_SCOPE_PASS 8")
	quit()


func _check_turn(initial: Key, reverse: Key, phase: int, maximum: float, replant: bool) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker := current_scene.get_node("Walker") as Walker
	var actor := walker._avatar
	_key(KEY_SHIFT, true)
	_key(initial, true)
	for i in phase:
		await physics_frame
	if walker._relaxed_replant_age >= 0.0:
		_fail("Straight walk armed the about-face")
		return false
	var previous: Array[Transform3D] = [actor._shoes[0].global_transform, actor._shoes[1].global_transform]
	_key(initial, false)
	_key(reverse, true)
	var peak := 0.0
	var armed := false
	for i in 22:
		await physics_frame
		armed = armed or walker._relaxed_replant_age >= 0.0
		var soles: Array[float] = []
		for side in 2:
			var pose: Transform3D = actor._shoes[side].global_transform
			var heel: Vector3 = pose * Walker.PACE_RELEASE_HEEL
			var toe: Vector3 = pose * Walker.PACE_RELEASE_TOE
			peak = maxf(peak, maxf(heel.distance_to(previous[side] * Walker.PACE_RELEASE_HEEL),
				toe.distance_to(previous[side] * Walker.PACE_RELEASE_TOE)))
			soles.append(minf(heel.y, toe.y) - actor.global_position.y)
			previous[side] = pose
		if soles.min() < -0.002 or soles.min() > 0.008:
			_fail("Lost clear level-floor support: %s" % [soles])
			return false
	_key(reverse, false)
	_key(KEY_SHIFT, false)
	if walker._relaxed_replant_age >= 0.0 or armed != replant or peak > maximum:
		_fail("Wrong visual transfer for %d to %d, warm-up %d: %.4f" % [initial, reverse, phase, peak])
		return false
	return true
