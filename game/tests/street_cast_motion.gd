extends "res://tests/street_cast_review.gd"
## Continuous motion review from the unmodified player camera. Positions,
## routing, animation and traffic all belong to the ordinary street scene.

const Human = preload("res://street/street_human.gd")

const _VIEW_MIN := 75.0
const _VIEW_MAX := 125.0
const _MIN_READABLE_FRAMES := 90
# At 60 physics ticks/s: approach Oficina, pause, cross west, then wait
# near the Mercado sidewalk while the dock worker reaches its normal U-turn.
const _ROUTE := [[KEY_D, 59], [KEY_W, 241], [0, 96], [KEY_A, 143], [KEY_W, 274], [0, 274]]


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var origin := walker.global_position
	var camera: Camera3D = root.get_camera_3d()
	var residents := current_scene.get_node("Pedestrians").get_children()
	var jacket: Node3D = residents[0]
	var dock: Node3D = residents[2]
	var jacket_model: Node3D = jacket.get_node("StreetHuman")
	var dock_model: Node3D = dock.get_node("StreetHuman")
	if jacket_model.outfit_id != "work jacket" or dock_model.outfit_id != "dock worker":
		_fail("Natural cast route no longer shows the expected distinct outfits")
		return
	var traffic: Node3D = current_scene.get_node("TrafficWest")
	var traffic_origin := traffic.global_position
	var traffic_travel := 0.0
	var ticks := 0
	var current_runs := [0, 0]
	var longest_runs := [0, 0]
	var minimum_heights := [INF, INF]
	var maximum_heights := [0.0, 0.0]
	var first_views := [-1, -1]
	var last_views := [-1, -1]
	var dock_turn_start := -1
	var dock_turn_finish := -1
	var dock_departure_z := dock.global_position.z
	var early_swing_samples := [0, 0]
	var early_swing_min := INF
	# Sample actual torso height before and after the dock worker's planted
	# turnaround. Ignore the reported turn itself, which has its own guard.
	var dock_peak_step := 0.0
	var dock_peak_accel := 0.0
	var dock_last_height: float = dock_model._body.global_position.y
	var dock_last_step := 0.0
	var dock_samples := 0
	var dock_free_roll := 0.0
	var dock_support_roll := 0.0
	var dock_arm_samples := 0
	var jacket_trailing_elbow := [0.0, 0.0]
	var jacket_elbow_samples := [0, 0]
	var jacket_last_swing := [0.0, 0.0]
	for leg in _ROUTE:
		var key: Key = leg[0]
		if key != 0:
			_key(key, true)
		for _tick in leg[1]:
			await physics_frame
			ticks += 1
			var torso_height: float = dock_model._body.global_position.y
			var torso_step := torso_height - dock_last_height
			if (ticks >= 868 and ticks <= 909) or (ticks >= 1005 and ticks <= 1035):
				dock_peak_step = maxf(dock_peak_step, absf(torso_step))
				dock_peak_accel = maxf(dock_peak_accel, absf(torso_step - dock_last_step))
				dock_samples += 1
			dock_last_step = torso_step
			dock_last_height = torso_height

			if camera != root.get_camera_3d() or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
				if key != 0:
					_key(key, false)
				_fail("The continuous review left the production walking camera")
				return
			# On the westbound crossing, the ordinary camera sees the surveyor
			# from the side. Sample both full-speed swings just after toe-off.
			if key == KEY_A and ticks >= 420 and walker.is_on_floor() and not walker.is_on_wall():
				for side in 2:
					var phase := fposmod(walker._stride / Human.JOG_CYCLE_METRES + 0.5 * side, 1.0)
					var swing := inverse_lerp(Human.JOG_STANCE, 1.0, phase)
					if swing < 0.20 or swing > 0.25 or walker._shoe_held[side]:
						continue
					var ankle: Node3D = walker._avatar._ankles[side]
					var boot: MeshInstance3D = ankle.get_node("StreetShoe")
					var local: Vector3 = walker._avatar.to_local(boot.global_position)
					if local.z < 0.19:
						_fail("Jog heel did not recover behind the body: %.3f m" % local.z)
						return
					early_swing_min = minf(early_swing_min, local.y - Human.SOLE_HEIGHT)
					early_swing_samples[side] += 1
			traffic_travel = maxf(traffic_travel, traffic_origin.distance_to(traffic.global_position))
			for index in 2:
				var model := jacket_model if index == 0 else dock_model
				var height := _natural_height(walker, camera, model)
				if height == 0.0:
					if index == 1 and dock_turn_finish == -1:
						dock_turn_start = -1
					current_runs[index] = 0
					continue
				if first_views[index] == -1:
					first_views[index] = ticks
				last_views[index] = ticks
				current_runs[index] += 1
				longest_runs[index] = maxi(longest_runs[index], current_runs[index])
				minimum_heights[index] = minf(minimum_heights[index], height)
				maximum_heights[index] = maxf(maximum_heights[index], height)
				if index == 0 and jacket._wait_shift < 0.001:
					for side in 2:
						var swing: float = jacket_model._shoulders[side].rotation.x
						# Observe the forward shoulder crossing neutral and
						# returning; the elbow should still carry its lag.
						if absf(swing) <= 0.025 and jacket_last_swing[side] > swing + 0.004:
							var rig: Skeleton3D = jacket_model._arm_rigs[side]
							var flex := rig.get_bone_pose_rotation(1).get_angle()
							jacket_trailing_elbow[side] = maxf(jacket_trailing_elbow[side], flex)
							jacket_elbow_samples[side] += 1
						jacket_last_swing[side] = swing
				if index == 1:
					var heading_change := absf(angle_difference(0.0, dock.rotation.y))
					# In the side-on middle support step only the free arm
					# should separate from the body, not the planted side.
					if heading_change > 1.30 and heading_change < 1.85:
						var free_baseline: float = dock_model._shoulder_rest[1].basis.orthonormalized().get_euler().z
						var support_baseline: float = dock_model._shoulder_rest[0].basis.orthonormalized().get_euler().z
						dock_free_roll = maxf(dock_free_roll, dock_model._shoulders[1].rotation.z - free_baseline)
						dock_support_roll = maxf(dock_support_roll, absf(dock_model._shoulders[0].rotation.z - support_baseline))
						dock_arm_samples += 1
					if heading_change > 0.12 and heading_change < 2.98 and dock_turn_start == -1:
						dock_turn_start = ticks
					if dock_turn_start >= 0 and heading_change >= 3.0 and dock_turn_finish == -1:
						dock_turn_finish = ticks
						dock_departure_z = dock.global_position.z
		if key != 0:
			_key(key, false)
	for index in 2:
		print("GSA_OTA_MOTION_VIEW %s readable ticks %d..%d, longest %.2f s, %.1f..%.1f px at 540p" % [
			jacket_model.outfit_id if index == 0 else dock_model.outfit_id,
			first_views[index], last_views[index], longest_runs[index] / 60.0,
			minimum_heights[index], maximum_heights[index]])
	var turn_ticks := dock_turn_finish - dock_turn_start
	var travel := walker.global_position - origin
	if (longest_runs[0] < _MIN_READABLE_FRAMES or longest_runs[1] < _MIN_READABLE_FRAMES
			or dock_turn_start < 0 or turn_ticks < 15 or turn_ticks > 60
			or dock.global_position.z < dock_departure_z + 0.60
			or travel.z > -35.0 or not walker.is_on_floor() or traffic_travel < 12.0):
		_fail("Incomplete natural motion review: walker delta %s, dock turn ticks %d, traffic %.1f m" %
			[str(travel), turn_ticks, traffic_travel])
		return
	print("GSA_OTA_MOTION_TURN visible from %.2f s for %.2f s; traffic moved %.1f m" %
		[dock_turn_start / 60.0, turn_ticks / 60.0, traffic_travel])
	if early_swing_samples[0] < 4 or early_swing_samples[1] < 4 or early_swing_min < 0.129:
		_fail("Trailing jog shoe recovered too low: %.1f mm over %s side-view samples" %
			[1000.0 * early_swing_min, str(early_swing_samples)])
		return
	print("GSA_OTA_EARLY_JOG_HEEL_PASS %.1f mm minimum over %s side-view samples" %
		[1000.0 * early_swing_min, str(early_swing_samples)])
	if dock_samples != 73 or dock_peak_step < 0.006 or dock_peak_step > 0.022 or dock_peak_accel > 0.015:
		_fail("Dock worker needs a continuous turnout load: %.1f mm/frame, %.1f mm/frame²" %
			[1000.0 * dock_peak_step, 1000.0 * dock_peak_accel])
		return
	print("GSA_OTA_DOCK_ENDPOINT_SUPPORT_PASS")
	if dock_arm_samples < 4 or dock_free_roll < 0.15 or dock_free_roll > 0.171 or dock_support_roll > 0.0001:
		_fail("Dock turn should open only the unloaded arm: %.2f / %.2f degrees across %d views" % [
			rad_to_deg(dock_free_roll), rad_to_deg(dock_support_roll), dock_arm_samples])
		return
	print("GSA_OTA_DOCK_TURN_ARM_PASS %.2f degrees over %d ordinary views" % [rad_to_deg(dock_free_roll), dock_arm_samples])
	if mini(jacket_elbow_samples[0], jacket_elbow_samples[1]) < 3 \
			or minf(jacket_trailing_elbow[0], jacket_trailing_elbow[1]) < 0.11 \
			or maxf(jacket_trailing_elbow[0], jacket_trailing_elbow[1]) > 0.25:
		_fail("Work jacket elbows should ease through the forward swing: %s over %s" %
			[str(jacket_trailing_elbow), str(jacket_elbow_samples)])
		return
	print("GSA_OTA_WORK_JACKET_ELBOW_FOLLOW_PASS %.3f/%.3f rad across %s views" %
		[jacket_trailing_elbow[0], jacket_trailing_elbow[1], str(jacket_elbow_samples)])
	print("GSA_OTA_LIVE_CAST_MOTION_PASS")
	quit()


func _natural_height(walker: CharacterBody3D, camera: Camera3D, model: Node3D) -> float:
	if not walker.is_on_floor():
		return 0.0
	var feet := model.to_global(Vector3(0.0, 0.04, 0.0))
	var head := model.to_global(Vector3(0.0, 1.72, 0.0))
	if camera.is_position_behind(feet):
		return 0.0
	var height := _height(camera, feet, head)
	if height < _VIEW_MIN or height > _VIEW_MAX or not _readable(walker, camera, feet, head, 8.0):
		return 0.0
	return height
