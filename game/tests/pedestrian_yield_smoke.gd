extends SceneTree
## Put the live Walker in the resident's ordinary path, then step aside.
const Pedestrian = preload("res://street/pedestrian.gd")
const Walker = preload("res://street/walker.gd")
const StreetHuman = preload("res://street/street_human.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Walker = current_scene.get_node("Walker")
	var resident: Pedestrian = current_scene.get_node("Pedestrians").get_child(2)
	var camera := root.get_camera_3d()
	var capture := OS.get_environment("GSA_OTA_STREET_CAPTURE") if DisplayServer.get_name() != "headless" else ""
	if not await _case(walker, resident, camera, false, capture) or \
			not await _case(walker, resident, camera, true, capture) or not _blocked_view(resident) or \
			not _coat_wait_hand() or not _quilted_wait_hand() or not _offer_does_not_repose_other_residents() or \
			not _quilted_turn_lead() or not _dock_head_incline() or not _track_wait_forearms() or \
			not _dock_turn_follow() or not _dock_free_wait_hand():
		quit(1)
		return
	print("GSA_OTA_DOCK_SIDEWALK_OFFER_PASS")
	print("GSA_OTA_PEDESTRIAN_YIELD_PASS")
	quit()


func _dock_free_wait_hand() -> bool:
	var resident: Pedestrian = current_scene.get_node("Pedestrians").get_child(2)
	var avatar: StreetHuman = resident._avatar
	var outfit := avatar.outfit_id
	var waist := avatar._leg_rig.get_node("StreetWaist") as MeshInstance3D
	if outfit != "dock worker":
		return false
	resident._ack_smile = 0.0
	resident._ack_pitch = 0.0
	resident._glance_chest = 0.11
	resident._glance_yaw = 0.32
	for leg in resident._legs:
		var t := leg.starts_at + 0.47 * leg.travel_time
		for rear: float in [-1.0, 1.0]:
			resident._wait_side = rear
			var previous := Vector3.ZERO
			for tick in 61:
				var load_amount := minf(tick, 60 - tick) / 30.0
				resident._wait_shift = load_amount
				# Suppress only the optional style layer for this otherwise
				# identical body/same weight-shift control sample.
				avatar.outfit_id = ""
				resident._sample_pose(t, 0.0)
				var lower := _quilted_lower_pose(resident)
				var head := avatar._head_pivot.global_transform
				var right := avatar.wheel_palm_position(1)
				var left_world := avatar.wheel_palm_position(0)
				var left := avatar._body.to_local(left_world)
				avatar.outfit_id = outfit
				resident._sample_pose(t, 0.0)
				var world_hand := avatar.wheel_palm_position(0)
				var hand := avatar._body.to_local(world_hand)
				var waist_hand := waist.to_local(world_hand)
				var waist_box := waist.mesh.get_aabb()
				var waist_gap := waist_hand.distance_to(waist_hand.clamp(waist_box.position, waist_box.end))
				var waist_stock := waist.to_local(left_world)
				var stock_gap := waist_stock.distance_to(waist_stock.clamp(waist_box.position, waist_box.end))
				if not _quilted_pose_matches(lower, _quilted_lower_pose(resident)) \
						or not head.is_equal_approx(avatar._head_pivot.global_transform) \
						or not right.is_equal_approx(avatar.wheel_palm_position(1)) or waist_gap < minf(0.018, stock_gap - 0.001):
					push_error("Dock free hand changed support, gaze, other arm, or waist clearance: %.4f vs %.4f m at %s/%d" % [waist_gap,stock_gap,rear,tick])
					return false
				var offset := hand - left
				if ((tick == 0 or tick == 60) and offset.length() > 0.0001) \
						or (tick == 30 and (offset.z > -0.06 or offset.length() < 0.09 or offset.length() > 0.15)) \
						or (tick > 0 and offset.distance_to(previous) > 0.013):
					push_error("Dock free hand did not gather and release continuously: %s" % offset)
					return false
				previous = offset
	resident._wait_shift = 0.0
	print("GSA_OTA_DOCK_WAIT_FREE_HAND_PASS")
	return true


func _dock_head_incline() -> bool:
	var resident: Pedestrian = current_scene.get_node("Pedestrians").get_child(2)
	var avatar: StreetHuman = resident._avatar
	if avatar.outfit_id != "dock worker":
		push_error("Dock acknowledgment fixture changed")
		return false
	resident.set_process(false)
	resident.set_physics_process(false)
	resident._rest_clock = 0.74
	var leg := resident._legs[0]
	var time := leg.starts_at + leg.travel_time * 0.5
	for direction: float in [-1.0, 1.0]:
		resident._glance_yaw = direction * 0.31
		resident._ack_pitch = -0.10
		resident._ack_smile = 0.0
		resident._sample_pose(time, 0.0)
		var base_roll := avatar._head_pivot.rotation.z
		var pitch := avatar._head_pivot.rotation.x
		var lower := _quilted_lower_pose(resident)
		for weight: float in [0.0, 0.25, 0.75, 1.0, 0.75, 0.25, 0.0]:
			resident._ack_smile = weight
			resident._sample_pose(time, 0.0)
			var roll := angle_difference(base_roll, avatar._head_pivot.rotation.z) * direction
			if roll < deg_to_rad(6.0) * weight - 0.0001 or \
					roll > deg_to_rad(9.0) * weight + 0.0001 or \
					not is_equal_approx(avatar._head_pivot.rotation.x, pitch) or \
					not _quilted_pose_matches(lower, _quilted_lower_pose(resident)):
				push_error("Dock acknowledgment must incline toward the visitor and release without altering stance")
				return false
	print("GSA_OTA_DOCK_HEAD_INCLINE_PASS")
	return true


func _dock_turn_follow() -> bool:
	var resident: Pedestrian = current_scene.get_node("Pedestrians").get_child(2)
	var model: StreetHuman = resident._avatar
	if model.outfit_id != "dock worker" or resident._legs.size() != 2:
		return false
	resident._glance_chest = 0.0
	resident._glance_yaw = 0.18
	for leg in resident._legs:
		if leg.corner_radius > 0.0 or absf(leg.turn_angle) < deg_to_rad(165.0):
			return false
		var start := leg.starts_at + leg.travel_time
		resident._elapsed = start + leg.turn_time * 0.02
		if not resident._corner_look().is_zero_approx():
			return false
		resident._elapsed = start + leg.turn_time * 0.22
		var ahead := resident._corner_look() * signf(leg.turn_angle)
		if ahead.x <= 0.0 or ahead.y <= ahead.x or ahead.y > deg_to_rad(34.0):
			push_error("Dock U-turn must let the eyes lead without looking behind the body.")
			return false
		resident._elapsed = start + leg.turn_time * 0.88
		if not resident._corner_look().is_zero_approx():
			return false
		for phase: float in [0.0, 0.24, 0.5, 0.76, 1.0]:
			for direction: float in [-1.0, 1.0]:
				resident._sample_pose(start + minf(phase, 0.999) * leg.turn_time)
				var lower := _quilted_lower_pose(resident)
				var waist := model._body.to_global(Vector3.UP * StreetHuman.HIP_HEIGHT)
				var yaw := model._body.rotation.y
				model.display_dock_turn_weight(phase, direction, 0.18)
				var lag := angle_difference(yaw, model._body.rotation.y) * direction
				var good := (lag < -0.14 and lag > -0.19) if phase == 0.24 else \
					((lag > 0.14 and lag < 0.19) if phase == 0.76 else absf(lag) < 0.001)
				if not good or not _quilted_pose_matches(lower, _quilted_lower_pose(resident)) or \
						not model._body.to_global(Vector3.UP * StreetHuman.HIP_HEIGHT).is_equal_approx(waist):
					push_error("Shoulders must trail then catch up without moving their planted support.")
					return false
				if absf(model._head_pivot.rotation.y - (0.18 + yaw - model._body.rotation.y)) > 0.0001:
					push_error("The dock turn chest overlay pulled the authored gaze.")
					return false
	print("GSA_OTA_DOCK_TURN_FOLLOW_PASS")
	return true


func _quilted_turn_lead() -> bool:
	# Use both original endpoint poses, with attention either disengaged or
	# directed away from the turn. The overlay must leave all support targets.
	var resident: Pedestrian = current_scene.get_node("Pedestrians").get_child(4)
	var avatar: StreetHuman = resident._avatar
	if avatar.outfit_id != "quilted vest" or resident._legs.size() != 2:
		push_error("Quilted-vest turnaround fixture changed")
		return false
	resident.set_process(false)
	resident.set_physics_process(false)
	resident._glance_chest = 0.0
	resident._glance_yaw = 0.0
	for leg in resident._legs:
		if leg.corner_radius > 0.0:
			push_error("The shoulder lead must use an ordinary endpoint")
			return false
		for pivot: float in [0.0, 0.01, 0.22, 0.50, 0.78, 0.99]:
			var time := leg.starts_at + leg.travel_time + pivot * leg.turn_time
			resident._eye_yaw = 0.16 # Full attention suppresses the optional shoulder lead.
			resident._sample_pose(time)
			var lower := _quilted_lower_pose(resident)
			var head_local := avatar._head_pivot.transform
			var yaw := avatar._body.rotation.y
			resident._eye_yaw = 0.0
			resident._sample_pose(time)
			var lead := angle_difference(yaw, avatar._body.rotation.y) * signf(leg.turn_angle)
			if not _quilted_pose_matches(lower, _quilted_lower_pose(resident)) or \
					not head_local.is_equal_approx(avatar._head_pivot.transform):
				push_error("A quilted-vest shoulder lead moved its shoes, pelvis or local gaze")
				return false
			var timely := (lead > 0.10 and lead < 0.18) if pivot == 0.22 else \
				((lead < -0.10 and lead > -0.18) if pivot == 0.78 else absf(lead) < 0.001)
			if not timely:
				push_error("The quilted resident did not lead and settle at the expected point: %.6f" % lead)
				return false
			resident._eye_yaw = 0.085
			resident._sample_pose(time)
			var feathered := angle_difference(yaw, avatar._body.rotation.y)
			if absf(lead) > 0.10 and (absf(feathered) <= 0.015 or absf(feathered) >= absf(lead) - 0.015):
				push_error("The ordinary glance should ease the shoulder lead down without switching it abruptly")
				return false
	print("GSA_OTA_QUILTED_TURN_LEAD_PASS")
	return true


func _quilted_lower_pose(resident: Pedestrian) -> Array[Transform3D]:
	return [resident.global_transform, resident._avatar._leg_rig.global_transform,
		resident._avatar._ankles[0].global_transform, resident._avatar._ankles[1].global_transform]


func _quilted_pose_matches(a: Array[Transform3D], b: Array[Transform3D]) -> bool:
	for i in a.size():
		if not a[i].is_equal_approx(b[i]):
			return false
	return true


func _coat_wait_hand() -> bool:
	var coat := StreetHuman.new()
	root.add_child(coat)
	coat.walk(10.0, 0.0, 34.2)
	coat.rest(0.3, 1.0)
	var neutral := coat._arm_rigs[1].get_bone_pose_rotation(1).get_euler().x
	var neutral_shoulder := coat._shoulders[1].rotation
	var free_arm := coat._arm_rigs[0].get_bone_pose_rotation(1)
	var soles := PackedVector3Array()
	for ankle: Node3D in coat._ankles:
		soles.append(ankle.to_global(Vector3.DOWN * StreetHuman.SOLE_HEIGHT))
	var added := PackedFloat32Array()
	for weight: float in [0.0, 0.30, 0.48, 0.65, 0.82, 1.0, 0.82, 0.65, 0.48, 0.30, 0.0]:
		coat.walk(10.0, 0.0, 34.2)
		coat.rest(0.3, 1.0)
		coat.settle_wait(weight, 1.0)
		added.append(coat._arm_rigs[1].get_bone_pose_rotation(1).get_euler().x - neutral)
		if weight == 0.0 and not coat._shoulders[1].rotation.is_equal_approx(neutral_shoulder):
			coat.queue_free()
			push_error("The eased coat hand left a turned shoulder after release")
			return false
		for side in 2:
			var sole := coat._ankles[side].to_global(Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
			if sole.distance_to(soles[side]) > 0.00001:
				coat.queue_free()
				push_error("Coat hand rest moved a planted sole")
				return false
		if not coat._arm_rigs[0].get_bone_pose_rotation(1).is_equal_approx(free_arm):
			coat.queue_free()
			push_error("Coat hand rest should not pull the opposite elbow")
			return false
	coat.queue_free()
	for i in 5:
		if not is_equal_approx(added[i], added[10 - i]) or added[i + 1] < added[i]:
			push_error("Coat hand should settle and release over the same eased path")
			return false
	if absf(added[0]) > 0.00001 or absf(added[1]) > 0.00001 or absf(added[5] - 0.91) > 0.0001:
		push_error("Only the settled coat arm should bend toward its pocket")
		return false
	print("Coat hand: %.2f rad of one-sided elbow rest, clean release." % added[5])
	print("GSA_OTA_WORK_COAT_WAIT_HAND_PASS")
	return true


func _quilted_wait_hand() -> bool:
	# Repeatedly sample the real resident so any carried yaw or roll
	# accumulates and fails instead of being hidden by fresh test models.
	var resident: Pedestrian = current_scene.get_node("Pedestrians").get_child(4)
	var avatar: StreetHuman = resident._avatar
	if avatar.outfit_id != "quilted vest":
		push_error("Quilted-vest wait fixture changed")
		return false
	resident.set_process(false)
	resident.set_physics_process(false)
	for leg in resident._legs:
		var time := leg.starts_at + leg.travel_time * 0.47
		for rear: float in [-1.0, 1.0]:
			resident._wait_side = rear
			resident._rest_clock = 0.65
			resident._wait_shift = 0.0
			resident._sample_pose(time, 0.0)
			var lower := _quilted_lower_pose(resident)
			var free_arm := avatar._shoulders[1].transform
			var free_elbow := avatar._arm_rigs[1].get_bone_pose_rotation(1)
			var neutral := avatar._shoulders[0].transform
			var neutral_elbow := avatar._arm_rigs[0].get_bone_pose_rotation(1)
			var previous := avatar._body.to_local(avatar.wheel_palm_position(0))
			for frame in 76:
				resident._wait_shift = clampf(minf(frame, 75.0 - frame) / 25.0, 0.0, 1.0)
				resident._sample_pose(time, 0.0)
				var palm := avatar._body.to_local(avatar.wheel_palm_position(0))
				if palm.distance_to(previous) > 0.027 or not _quilted_pose_matches(lower, _quilted_lower_pose(resident)) or \
						not avatar._shoulders[1].transform.is_equal_approx(free_arm) or \
						not avatar._arm_rigs[1].get_bone_pose_rotation(1).is_equal_approx(free_elbow):
					push_error("Wait hand validation at %s/%s/%s: delta %s, feet %s; free shoulder %s, elbow %s" % [leg.heading, rear, frame,palm.distance_to(previous),_quilted_pose_matches(lower,_quilted_lower_pose(resident)),avatar._shoulders[1].transform.is_equal_approx(free_arm),avatar._arm_rigs[1].get_bone_pose_rotation(1).is_equal_approx(free_elbow)])
					return false
				previous = palm
				if resident._wait_shift == 1.0 and (palm.x < -0.31 or palm.x > -0.235 or \
						palm.y < 0.94 or palm.y > 1.04 or palm.z < -0.18 or palm.z > -0.065):
					push_error("Hand did not rest beside the waist across the held wait: %s" % palm)
					return false
			if not avatar._shoulders[0].transform.is_equal_approx(neutral) or \
					not avatar._arm_rigs[0].get_bone_pose_rotation(1).is_equal_approx(neutral_elbow):
				push_error("Wait hand did not return to the unchanged neutral shoulder and elbow")
				return false
	resident._wait_shift = 0.0
	print("GSA_OTA_QUILTED_WAIT_HAND_PASS")
	return true


func _track_wait_forearms() -> bool:
	var resident: Pedestrian = current_scene.get_node("Pedestrians").get_child(3)
	var avatar: StreetHuman = resident._avatar
	if avatar.outfit_id != "track jacket":
		return false
	resident.set_process(false)
	resident.set_physics_process(false)
	resident._rest_clock = 0.57
	for leg in resident._legs:
		var time := leg.starts_at + leg.travel_time * 0.44
		for rear: float in [-1.0, 1.0]:
			resident._wait_side = rear
			resident._wait_shift = 0.0
			resident._sample_pose(time, 0.0)
			var lower := _quilted_lower_pose(resident)
			var hands := PackedVector3Array()
			for side in 2:
				hands.append(avatar._body.to_local(avatar.wheel_palm_position(side)))
			var prior := hands.duplicate()
			var held := PackedVector3Array()
			for frame in 112:
				resident._wait_shift = clampf(minf(frame, 111.0 - frame) / 28.0, 0.0, 1.0)
				resident._sample_pose(time, 0.0)
				if not _quilted_pose_matches(lower, _quilted_lower_pose(resident)):
					push_error("Runner's wait forearms moved the planted legs or route.")
					return false
				var current := PackedVector3Array()
				for side in 2:
					var palm := avatar._body.to_local(avatar.wheel_palm_position(side))
					current.append(palm)
					if palm.distance_to(prior[side]) > 0.022 or absf(palm.x - hands[side].x) > 0.022:
						push_error("Runner's wait forearms jumped or spread to the side.")
						return false
				if frame == 28:
					held = current.duplicate()
					var lead := 1 if rear < 0.0 else 0
					if hands[lead].z - held[lead].z < 0.16 or hands[1 - lead].z - held[1 - lead].z < 0.08 \
							or held[lead].z > held[1 - lead].z - 0.06:
						push_error("Runner's hands did not settle naturally in front: %s -> %s" % [hands,held])
						return false
				if frame > 28 and resident._wait_shift == 1.0:
					for side in 2:
						if current[side].distance_to(held[side]) > 0.0002:
							push_error("Held runner's arm pose accumulated across frames.")
							return false
				prior = current
			for side in 2:
				if prior[side].distance_to(hands[side]) > 0.0001:
					push_error("Runner's waiting arms did not release back to stock.")
					return false
	resident._wait_shift = 0.0
	print("GSA_OTA_TRACK_WAIT_FOREARMS_PASS")
	return true


func _offer_does_not_repose_other_residents() -> bool:
	for costume in [0, 1, 3, 4, 5]:
		var model := StreetHuman.new()
		model.variant = costume
		model.surveyor = costume == 5
		root.add_child(model)
		model.walk(9.0, 0.0, 34.0)
		model.rest(0.38, 1.0)
		var prior := model._shoulders[1].transform
		var wrist := model.wheel_palm_position(1)
		model.offer_sidewalk_space(1.0)
		var untouched := model._shoulders[1].transform == prior and model.wheel_palm_position(1) == wrist
		model.queue_free()
		if not untouched:
			push_error("The dock resident's offer changed another character")
			return false
	return true


func _case(walker: Walker, resident: Pedestrian, camera: Camera3D,
		return_leg: bool, capture: String) -> bool:
	var revision := "return" if return_leg else "outbound"
	# Test both approaches on the open Mercado sidewalk. The return
	# fixture starts on the real route, north of the encounter.
	if return_leg:
		resident._elapsed = resident._legs[1].starts_at + resident._time_at_distance(resident._legs[1], 2.4)
		resident._sample_pose(resident._elapsed)
	var longitudinal := -10.0
	var direction := 1.0 if return_leg else -1.0
	# Leave a slight camera-visible offset without moving outside the path.
	walker.global_position = Vector3(resident.start.x + 0.23, 0.962, longitudinal)
	walker.velocity = Vector3.ZERO
	for tick in 12:
		await physics_frame
	var minimum_gap := INF
	var held_frames := 0
	var dip_peak := 0.0
	var beats := 0
	var first_beat := -1
	var dipping := false
	var recorded_dip := false
	var smile_beats := 0
	var peak_smile := 0
	var was_smiling := false
	var upper_motion := 0.0
	var planted_drift := 0.0
	var prior_rate := 1.0
	var max_brake := 0.0
	var first_feet := PackedVector3Array()
	var first_head := Vector3.ZERO
	var caught_support := 0.0
	var count_settled := 0
	var maximum_lean := 0.0
	var first_free_palm := Vector3.ZERO
	var peak_offer := 0.0
	var greatest_palm_speed := 0.0
	var previous_palm := Vector3.ZERO
	for tick in 570:
		await physics_frame
		if camera != root.get_camera_3d() or not walker.is_on_floor():
			push_error("Fixture left the production walking camera or sidewalk")
			return false
		minimum_gap = minf(minimum_gap, _gap(walker, resident))
		max_brake = maxf(max_brake, prior_rate - resident._yield_rate)
		prior_rate = resident._yield_rate
		if resident._yield_mark < 0.0 or resident._yield_rate > 0.0:
			continue
		var model := resident._avatar
		if resident._wait_shift > 0.95:
			var rear := model.trailing_foot_side()
			if caught_support == 0.0:
				caught_support = resident._wait_side
			if resident._wait_side != caught_support or rear != caught_support:
				push_error("Stopped resident changed support feet while planted")
				return false
			var lean := -model._body.rotation.z * caught_support
			if lean < 0.027 or lean > 0.137:
				push_error("The shoulder line did not tip gently over the trailing support shoe: %.4f rad" % lean)
				return false
			count_settled += 1
			maximum_lean = maxf(maximum_lean, lean)
		peak_smile = maxi(peak_smile, model._smile_step)
		var smiling := model._smile_step > 0
		if smiling and not was_smiling:
			smile_beats += 1
		was_smiling = smiling
		var feet := PackedVector3Array()
		for ankle: Node3D in model._ankles:
			var sole := ankle.to_global(Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
			if absf(sole.y - resident.global_position.y) > 0.008:
				push_error("Resident waited with a shoe off the pavement")
				return false
			feet.append(sole)
		if held_frames == 0:
			first_feet = feet
			first_head = model._head_pivot.global_position
			first_free_palm = model.to_local(model.wheel_palm_position(1))
			previous_palm = first_free_palm
		var palm := model.to_local(model.wheel_palm_position(1))
		peak_offer = maxf(peak_offer, palm.y - first_free_palm.y)
		var frame_seconds := maxf(1.0 / 60.0, model.get_process_delta_time())
		greatest_palm_speed = maxf(greatest_palm_speed, previous_palm.distance_to(palm) / frame_seconds)
		previous_palm = palm
		for side in 2:
			planted_drift = maxf(planted_drift, first_feet[side].distance_to(feet[side]))
		upper_motion = maxf(upper_motion, first_head.distance_to(model._head_pivot.global_position))
		var dip := -model._head_pivot.rotation.x
		dip_peak = maxf(dip_peak, dip)
		if dip > deg_to_rad(4.0) and not dipping:
			dipping = true
			beats += 1
			if first_beat < 0:
				first_beat = held_frames
		elif dip < deg_to_rad(3.0):
			dipping = false
		if not capture.is_empty() and not recorded_dip and dip >= deg_to_rad(6.0):
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(capture.path_join("sidewalk-yield-%s-nod.png" % revision)) != OK:
				push_error("Could not save the sidewalk acknowledgment")
				return false
			recorded_dip = true
		held_frames += 1
		if held_frames == 90:
			break
	if count_settled < 36:
		push_error("The resident never finished settling over a planted trailing shoe")
		return false
	print("%s: rear support held %d frames, torso lean %.1f degrees." %
		[revision, count_settled, rad_to_deg(maximum_lean)])
	print("GSA_OTA_WAIT_WEIGHT_SHIFT_PASS")
	var held_at := resident.global_position
	print("%s: %d acknowledgment, first at held tick %d; head dip %.1f degrees" % [
		revision, beats, first_beat, rad_to_deg(dip_peak)])
	if beats != 1 or first_beat < 5 or dip_peak < deg_to_rad(6.0) or dip_peak > deg_to_rad(10.0) or dipping:
		push_error("Expected one restrained nod only after settling into the wait")
		return false
	if smile_beats != 1 or peak_smile != StreetHuman.SMILE_STEPS or was_smiling:
		push_error("The visible acknowledgment needs one subtle smile that returns to rest")
		return false
	if peak_offer < 0.14 or peak_offer > 0.21 or absf(previous_palm.y - first_free_palm.y) > 0.04 or \
			greatest_palm_speed > 3.4:
		push_error("Dock offer lift %.1f mm, settle %.1f mm, hand speed %.2f m/s" % [1000.0 * peak_offer,
			1000.0 * absf(previous_palm.y - first_free_palm.y), greatest_palm_speed])
		return false
	var neutral := resident._avatar._lip_poses[0]
	var smiled := resident._avatar._lip_poses[peak_smile]
	var a := neutral.get_aabb()
	var b := smiled.get_aabb()
	if neutral.get_faces().size() != smiled.get_faces().size() or b.size.x - a.size.x < 0.002 or \
			_lip_corner_y(smiled, 1.0) - _lip_corner_y(neutral, 1.0) < 0.003 or \
			_lip_corner_y(smiled, -1.0) - _lip_corner_y(neutral, -1.0) < 0.003 or \
			resident._avatar._lips.mesh != neutral:
		push_error("The smile must reshape the same painted mouth and restore the original mesh")
		return false
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(capture.path_join("sidewalk-yield-%s-held.png" % revision)) != OK:
			push_error("Could not save the held sidewalk camera pose")
			return false
	print("%s: gap %.1f mm, held %d frames, sole drift %.3f mm, head motion %.1f mm, max rate drop %.3f" % [
		revision, minimum_gap * 1000.0, held_frames, planted_drift * 1000.0, upper_motion * 1000.0, max_brake])
	if minimum_gap < 0.70 or minimum_gap > 1.22 or held_frames < 90 or \
			planted_drift > 0.002 or upper_motion < 0.002 or max_brake > 0.19:
		push_error("Resident did not ease into a planted wait before the surveyor")
		return false
	_key(KEY_D, true)
	for tick in 19:
		await physics_frame
	_key(KEY_D, false)
	var walker_clear := walker.global_position.x - resident.start.x
	for tick in 116:
		await physics_frame
	var passed := (resident.global_position.z - longitudinal) * direction
	var advance := (resident.global_position.z - held_at.z) * direction
	print("%s: surveyor moved clear %.3f m; resident resumed %.3f m, passed %.3f m" % [
		revision, walker_clear, advance, passed])
	if walker_clear < 1.0 or passed < 0.55 or advance < 1.55 or resident._yield_rate < 0.999 or \
			not is_equal_approx(resident.global_position.x, held_at.x):
		push_error("Resident did not resume the ordinary sidewalk path when the player moved aside")
		return false
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(capture.path_join("sidewalk-yield-%s-cleared.png" % revision)) != OK:
			push_error("Could not save the cleared sidewalk camera pose")
			return false
	return true


func _lip_corner_y(mesh: ArrayMesh, side: float) -> float:
	var widest := -INF
	var y := 0.0
	for point in mesh.get_faces():
		if point.x * side > widest:
			widest = point.x * side
			y = point.y
	return y


func _blocked_view(resident: Pedestrian) -> bool:
	# Feed a lost line of sight to the same state update used by physics.
	# Run after the live encounters so this cannot alter either route/camera.
	for tick in 30:
		resident._update_wait_ack(1.0 / 60.0, false, true)
	for tick in 45:
		resident._update_wait_ack(1.0 / 60.0, true, false)
	if absf(resident._ack_pitch) > 0.0001 or resident._ack_spent or resident._avatar._smile_step != 0 or \
			not _dock_gesture_restored(resident):
		push_error("An occluded yield must not trigger acknowledgment")
		return false
	for tick in 24:
		resident._update_wait_ack(1.0 / 60.0, true, true)
	if absf(resident._ack_pitch) < deg_to_rad(6.0) or _dock_gesture_restored(resident):
		push_error("Visible hold did not commit to a nod")
		return false
	for tick in 15:
		resident._update_wait_ack(1.0 / 60.0, true, false)
	if absf(resident._ack_pitch) > 0.0001 or resident._avatar._smile_step != 0 or \
			not _dock_gesture_restored(resident):
		push_error("An interrupted acknowledgment did not settle")
		return false
	for tick in 75:
		resident._update_wait_ack(1.0 / 60.0, true, true)
		if absf(resident._ack_pitch) > 0.0001 or resident._avatar._smile_step != 0 or \
					not _dock_gesture_restored(resident):
			push_error("The same wait replayed its acknowledgment")
			return false
	print("GSA_OTA_YIELD_ACK_OCCLUSION_PASS")
	print("GSA_OTA_WAIT_SMILE_PASS")
	return true


func _gap(a: Node3D, b: Node3D) -> float:
	var delta := a.global_position - b.global_position
	return Vector2(delta.x, delta.z).length()


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)


func _dock_gesture_restored(resident: Pedestrian) -> bool:
	var leg := resident._legs[0]
	resident._sample_pose(leg.starts_at + minf(leg.travel_time * 0.5, 4.0), 0.0)
	return absf(resident._avatar._arm_rigs[1].get_bone_pose_rotation(1).get_euler().x - 0.135) < 0.0001
