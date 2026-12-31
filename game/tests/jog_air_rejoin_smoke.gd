extends "res://tests/drive_loop_smoke.gd"
const Walker = preload("res://street/walker.gd")
# Input direction, final direction, turn tick, observed stock-grounded
# control or upper bound for the largest displayed heel/toe motion.
const CASES := [
	[KEY_W, KEY_S, 62, 0.285, true],
	[KEY_W, KEY_S, 63, 0.390, true],
	[KEY_S, KEY_W, 63, 0.310, true],
	[KEY_D, KEY_A, 63, 0.390, true],
	[KEY_W, KEY_S, 68, 0.210, false],
	[KEY_W, KEY_W, 63, 0.210, false],
]


func _run() -> void:
	for item: Array in CASES:
		if not await _probe(item):
			return _fail("Unplanted jog rejoin or one of its controls changed: %s" % [item])
	print("GSA_OTA_JOG_AIR_REJOIN_SCOPE_PASS 6")
	quit()


func _probe(item: Array) -> bool:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker := current_scene.get_node("Walker") as Walker
	if walker == null:
		return false
	var actor := walker._avatar
	_key(item[0], true)
	for i in item[2]:
		await physics_frame
	var previous := [actor._shoes[0].global_transform, actor._shoes[1].global_transform]
	_key(item[0], false)
	_key(item[1], true)
	var biggest := 0.0
	var moved_visibly := false
	for i in 12:
		await physics_frame
		if not walker.is_on_floor() or walker.is_on_wall() or absf(walker.velocity.length() - 4.5) > 0.001:
			return false
		for side in 2:
			var now := actor._shoes[side].global_transform
			var prior: Transform3D = previous[side]
			var heel := now * Walker.PACE_RELEASE_HEEL
			var toe := now * Walker.PACE_RELEASE_TOE
			biggest = maxf(biggest, maxf(heel.distance_to(prior * Walker.PACE_RELEASE_HEEL),
				toe.distance_to(prior * Walker.PACE_RELEASE_TOE)))
			if minf(heel.y, toe.y) < actor.global_position.y - 0.001:
				return false
			previous[side] = now
		if walker._air_rejoin_time > 0.0 and walker._air_rejoin_side >= 0:
			moved_visibly = true
	_key(item[1], false)
	return moved_visibly == item[4] and biggest <= float(item[3])
