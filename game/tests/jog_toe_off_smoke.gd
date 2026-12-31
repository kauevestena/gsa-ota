extends "res://tests/drive_loop_smoke.gd"
const Walker = preload("res://street/walker.gd")

# Controlled changes in pace-phase and facing. Bounds include both boot
# edges over the whole sequence, not just the old discontinuous frame.
const CASES := [
	[KEY_W, KEY_S, 68, 0.175, 0.215, 4],
	[KEY_W, KEY_S, 71, 0.218, 0.245, 4],
	[KEY_A, KEY_D, 53, 0.195, 0.235, 4],
	[KEY_S, KEY_W, 53, 0.178, 0.225, 5],
	# The independent unplanted-airborne rejoin now smooths this case;
	# its former 0.345 m maximum is not the expectation for a held boot.
	[KEY_W, KEY_S, 62, 0.265, 0.285, 7],
	[KEY_W, KEY_W, 68, 0.122, 0.135, 10],
]


func _run() -> void:
	for trial: Array in CASES:
		if not await _check(trial[0], trial[1], trial[2], trial[3], trial[4], trial[5]):
			_fail("Jog reversal scope changed: %s" % [trial])
			return
	print("GSA_OTA_JOG_TOE_OFF_SCOPE_PASS 6")
	quit()


func _check(start: Key, finish: Key, phase: int, low: float, high: float, flight_limit: int) -> bool:
	if change_scene_to_file("res://Title.tscn") != OK:
		return false
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Walker = current_scene.get_node("Walker")
	var actor := walker._avatar
	_key(start, true)
	for i in phase:
		await physics_frame
	var old := [actor._shoes[0].global_transform, actor._shoes[1].global_transform]
	_key(start, false)
	_key(finish, true)
	var peak := 0.0
	var floor_clear := true
	var flight_run := 0
	var longest := 0
	for i in 22:
		await physics_frame
		var min_height := INF
		for side in 2:
			var previous: Transform3D = old[side]
			var now: Transform3D = actor._shoes[side].global_transform
			for edge: Vector3 in [Walker.PACE_RELEASE_HEEL, Walker.PACE_RELEASE_TOE]:
				var point := now * edge
				min_height = minf(min_height, point.y - actor.global_position.y)
				peak = maxf(peak, point.distance_to(previous * edge))
			old[side] = now
		floor_clear = floor_clear and min_height >= -0.001 and not walker.is_on_wall()
		flight_run = flight_run + 1 if min_height > 0.005 else 0
		longest = maxi(longest, flight_run)
	_key(finish, false)
	print("Jog edge travel: %.3f m; consecutive both-shoes above floor: %d frames." % [peak, longest])
	return floor_clear and peak >= low and peak <= high and longest <= flight_limit
