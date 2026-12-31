extends "res://tests/street_cast_review.gd"
## Take public controls around the south crossing, then watch a resident on
## Travessa Norte. Neither the NPC nor the production camera is repositioned.

const Pedestrian = preload("res://street/pedestrian.gd")
const StreetHuman = preload("res://street/street_human.gd")
const CORNER := Vector3(14.55, 0.06, -20.65)
const CLIP_FRAMES := 30
const CLIP_TICK_STEP := 4


func _run() -> void:
	if not _capture_dir.is_empty() and DisplayServer.get_name() == "headless":
		_fail("Corner capture requires a graphical display")
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var resident: Pedestrian = current_scene.get_node("Pedestrians").get_child(3)
	if not _verify_cached_arcs(resident):
		return
	var model: Node3D = resident.get_node("StreetHuman")
	var walker: CharacterBody3D = current_scene.get_node("Walker")
	var camera := root.get_camera_3d()
	# Run all 1,044 keyboard ticks, but don't draw the unrecorded approach
	# on the software renderer. Resume normal drawing before camera review.
	var was_rendering := RenderingServer.render_loop_enabled
	RenderingServer.render_loop_enabled = false
	await _take_leg(KEY_D, 504)
	await _take_leg(KEY_W, 540)
	RenderingServer.render_loop_enabled = was_rendering
	if absf(walker.global_position.x - 17.8) > 0.4 or absf(walker.global_position.z + 17.5) > 0.4:
		_fail("Could not reach the north corner: %s" % walker.global_position)
		return
	var stage := 0
	var readable := 0
	var eyes_first := false
	var gaze_frames := 0
	var peak_gaze_pitch := 0.0
	var head_lead := 0.0
	var settle_yaw := INF
	var clip_start := -1
	var clip_frames := 0
	for tick in 380:
		await physics_frame
		if camera != root.get_camera_3d() or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
			_fail("Corner check left the production walking camera")
			return
		var where := resident.global_position
		var heading := angle_difference(0.0, resident.rotation.y)
		var head_yaw: float = model._head_pivot.rotation.y
		var feet := model.to_global(Vector3(0, 0.04, 0))
		var head := model.to_global(Vector3(0, 1.72, 0))
		var depth := -(camera.global_transform.affine_inverse() * feet).z
		var in_view := _readable(walker, camera, feet, head, depth)
		if in_view:
			readable += 1
			if absf(model._body.rotation.x) > 0.09:
				# At walking pace the jacket can lean into the stride; the
				# head should not carry that steep pitch onto the eyes.
				var look: Vector3 = -model._head_pivot.global_basis.z.normalized()
				peak_gaze_pitch = maxf(peak_gaze_pitch, absf(asin(clampf(look.y, -1.0, 1.0))))
				gaze_frames += 1
			if absf(heading) < 0.02 and where.z > CORNER.z:
				eyes_first = eyes_first or (model._eye_step <= -2 and absf(head_yaw) < deg_to_rad(6.0))
				head_lead = maxf(head_lead, head_yaw)
		var matches := false
		if in_view:
			match stage:
				0:
					matches = where.z > CORNER.z + 0.59 and where.z < CORNER.z + 0.68 and absf(heading) < 0.03
				1:
					matches = where.distance_to(CORNER + Vector3(-0.1464, 0.0, 0.1464)) < 0.055 and \
						absf(heading - PI / 4.0) < 0.09
				2:
					matches = where.x < CORNER.x - 0.55 and absf(where.z - CORNER.z) < 0.005 and \
						absf(heading - PI / 2.0) < 0.03
		if not _capture_dir.is_empty() and clip_start < 0 and in_view and \
				where.z <= CORNER.z + 0.90 and where.z > CORNER.z + 0.50 and absf(heading) < 0.03:
			clip_start = tick
		var record := clip_start >= 0 and clip_frames < CLIP_FRAMES and (tick - clip_start) % CLIP_TICK_STEP == 0
		if record or (matches and not _capture_dir.is_empty()):
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			if shot == null or shot.is_empty():
				_fail("Could not read the corner camera")
				return
			if record:
				if shot.save_png(_capture_dir.path_join("corner-seq-%02d.png" % clip_frames)) != OK:
					_fail("Could not record the continuous corner review")
					return
				clip_frames += 1
			if matches and shot.save_png(_capture_dir.path_join("resident-corner-%d.png" % stage)) != OK:
				_fail("Could not save a corner view")
				return
		if matches:
			print("GSA_OTA_CORNER_VIEW %d: %.1f px at 540p, %.1f° at %s" %
				[stage, _height(camera, feet, head), rad_to_deg(heading), where])
			stage += 1
			if stage == 3:
				settle_yaw = absf(head_yaw)
		if stage == 3 and (_capture_dir.is_empty() or clip_frames == CLIP_FRAMES):
			break
	if not _capture_dir.is_empty() and clip_frames != CLIP_FRAMES:
		_fail("Corner review did not record all %d evenly spaced frames" % CLIP_FRAMES)
		return
	if stage != 3 or readable < 45:
		_fail("Missed a readable approach, planted turn, or onwards walk: %d poses, %d frames" % [stage, readable])
		return
	if not eyes_first or head_lead < deg_to_rad(20.0) or settle_yaw > deg_to_rad(2.0):
		_fail("No eyes-first anticipation, insufficient head lead, or gaze held after the turn: %s, %.1f°, %.1f°" %
			[eyes_first, rad_to_deg(head_lead), rad_to_deg(settle_yaw)])
		return
	if gaze_frames < 12 or peak_gaze_pitch > deg_to_rad(4.0):
		_fail("Walking gaze did not stay steady above the leaning torso: %d frames, %.2f degrees" %
			[gaze_frames, rad_to_deg(peak_gaze_pitch)])
		return
	print("GSA_OTA_TRACK_GAZE_PASS %d readable frames, max pitch %.2f degrees." %
		[gaze_frames, rad_to_deg(peak_gaze_pitch)])
	print("Eyes led the turn, head led the body %.1f°, and settled within %.1f°." %
		[rad_to_deg(head_lead), rad_to_deg(settle_yaw)])
	if DisplayServer.get_name() == "headless":
		if not await _verify_corner_waits(walker, resident) or not _verify_corner_bank(walker, resident):
			return
	if not _verify_corner_support_blend(resident):
		return
	print("GSA_OTA_RESIDENT_CORNER_PASS")
	quit()


func _verify_cached_arcs(resident: Pedestrian) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 88317
	var cases := 0
	for leg in resident._legs:
		for sample in 300:
			var u := rng.randf()
			if resident._turn_path(leg, u) != _reference_turn_point(leg, u):
				_fail("Cached corner sampler moved the authored arc.")
				return false
			var point := leg.finish + Vector3(rng.randf_range(-2, 2), 0.0, rng.randf_range(-2, 2))
			var limit := 0.48 if sample % 2 == 0 else 0.65
			if resident._corner_route_distance(leg, point, limit) != _reference_corner_distance(leg, point, limit):
				_fail("Cached corner sampler changed yield distance or tolerance.")
				return false
			cases += 1
	print("GSA_OTA_RESIDENT_CACHED_ARCS_PASS ", cases)
	return true


func _reference_turn_point(leg: Pedestrian.WalkLeg, u: float) -> Vector3:
	if leg.corner_radius <= 0.0:
		return leg.finish
	var ahead := Vector3.FORWARD.rotated(Vector3.UP, leg.heading)
	var center := leg.finish + Vector3.UP.cross(ahead) * (signf(leg.turn_angle) * leg.corner_radius)
	return center + (leg.finish - center).rotated(Vector3.UP, leg.turn_angle * u)


func _reference_corner_distance(leg: Pedestrian.WalkLeg, point: Vector3, limit: float) -> float:
	var metres := leg.corner_radius * absf(leg.turn_angle)
	var exit := _reference_turn_point(leg, 1.0)
	var outgoing := Vector3.FORWARD.rotated(Vector3.UP, leg.heading + leg.turn_angle)
	var onward := clampf((point - exit).dot(outgoing), 0.0, 0.65)
	var best := point.distance_squared_to(exit + outgoing * onward)
	var distance := metres + onward
	for slot in 12:
		var u := slot / 12.0
		var gap := point.distance_squared_to(_reference_turn_point(leg, u))
		if gap < best:
			best = gap
			distance = u * metres
	return distance if best <= limit * limit else -1.0


func _verify_corner_waits(walker: CharacterBody3D, resident: Pedestrian) -> bool:
	# Set up a player just beyond the bend, out of the old straight-ahead
	# detection lane. Exercise both directions, including an actual step aside.
	for index in [0, 2]:
		var leg := resident._legs[index]
		var blocker := Vector3(13.82, 0.963, -20.65) if index == 0 else Vector3(14.55, 0.963, -19.92)
		var onward := Vector3.LEFT if index == 0 else Vector3.BACK
		resident._elapsed = leg.starts_at + leg.travel_time - 1.38
		resident._yield_mark = -1.0
		resident._yield_rate = 1.0
		resident._sample_pose(resident._elapsed)
		walker.global_position = blocker
		walker.velocity = Vector3.ZERO
		var gap := INF
		var held := 0
		var drift := 0.0
		var anchors := PackedVector3Array()
		var wrist_peak := 0.0
		var wrist_final := 0.0
		var wrist_delta := 0.0
		var visitor_gap := INF
		var prior_wrist := Vector3.INF
		for frame in 250:
			await physics_frame
			var offset := walker.global_position - resident.global_position
			gap = minf(gap, Vector2(offset.x, offset.z).length())
			if resident._yield_mark < 0.0 or resident._yield_rate > 0.005:
				continue
			for side in 2:
				var ankle := resident._avatar._ankles[side]
				var sole := ankle.to_global(Vector3.DOWN * StreetHuman.SOLE_HEIGHT)
				if absf(sole.y - resident.global_position.y) > 0.008:
					_fail("The resident waited at the bend with a shoe in the air")
					return false
				if held == 0:
					anchors.append(sole)
				drift = maxf(drift, anchors[side].distance_to(sole))
			var model: StreetHuman = resident._avatar
			var hand := model.wheel_palm_position(1)
			var relative_hand := hand - walker.global_position
			visitor_gap = minf(visitor_gap, Vector2(relative_hand.x, relative_hand.z).length())
			var wrist := model.to_local(hand)
			if prior_wrist.is_finite():
				wrist_delta = maxf(wrist_delta, prior_wrist.distance_to(wrist))
			prior_wrist = wrist
			wrist_peak = maxf(wrist_peak, wrist.y)
			wrist_final = wrist.y
			held += 1
			if held == 90:
				break
		if not walker.is_on_floor() or gap < 0.70 or gap > 1.23 or held < 90 or drift > 0.002:
			_fail("Corner yield %d did not hold a planted stance: %.3f m gap, %d frames" % [index, gap, held])
			return false
		if wrist_peak < 1.0 or wrist_peak > 1.10 or wrist_final > 0.94 or wrist_delta > 0.035 or visitor_gap < 0.28:
			_fail("Track-jacket acknowledgment must lift once, clear the visitor, and settle before walking.")
			return false
		await _take_leg(KEY_S if index == 0 else KEY_D, 18)
		for frame in 165:
			await physics_frame
		var passed := (resident.global_position - blocker).dot(onward)
		if resident._yield_mark >= 0.0 or passed < 0.60:
			_fail("Corner yield %d did not resume past the cleared bend: %.3f m" % [index, passed])
			return false
		print("Corner yield %d: %.3f m gap, %.3f mm planted drift; resumed %.3f m past." %
			[index, gap, drift * 1000.0, passed])
	print("GSA_OTA_RESIDENT_CORNER_YIELD_PASS")
	print("GSA_OTA_TRACK_PRIVATE_WAIT_GESTURE_PASS 2")
	return true


func _verify_corner_bank(walker: CharacterBody3D, resident: Pedestrian) -> bool:
	resident.set_process(false)
	resident.set_physics_process(false)
	var avatar: StreetHuman = resident._avatar
	var arcs := 0
	for leg in resident._legs:
		if leg.corner_radius <= 0.0:
			continue
		arcs += 1
		for phase: float in [0.0, 0.15, 0.5, 0.85, 1.0]:
			for nearby: bool in [false, true]:
				resident._yield_rate = 1.0
				resident._elapsed = leg.starts_at + leg.travel_time + leg.turn_time * phase
				avatar.clear_curved_walk_arm()
				resident._sample_pose(resident._elapsed)
				walker.global_position = resident.global_position + Vector3(1.0 if nearby else 3.0, 0.9, 0.0)
				var route := resident.global_transform
				var pelvis := avatar._leg_rig.global_transform
				var left := avatar._ankles[0].global_transform
				var right := avatar._ankles[1].global_transform
				var pitch: float = -avatar._head_pivot.global_basis.z.normalized().y
				var roll: float = avatar._body.rotation.z
				var outside := 1 if leg.turn_angle > 0.0 else 0
				var outside_rig := avatar._arm_rigs[outside]
				var inside_rig := avatar._arm_rigs[1 - outside]
				var upper := outside_rig.get_bone_pose_rotation(0)
				var elbow := outside_rig.get_bone_pose_rotation(1)
				var inner_elbow := inside_rig.get_bone_pose_rotation(1)
				var cap := outside_rig.get_bone_pose_rotation(2)
				resident._display_curved_walk_arm()
				var bank: float = (avatar._body.rotation.z - roll) * signf(leg.turn_angle)
				var expected := 0.0 if nearby else 0.16 * pow(sin(PI * phase), 2.0)
				if absf(bank - expected) > 0.001 or route != resident.global_transform \
						or pelvis != avatar._leg_rig.global_transform or left != avatar._ankles[0].global_transform \
						or right != avatar._ankles[1].global_transform \
						or absf(pitch + avatar._head_pivot.global_basis.z.normalized().y) > 0.01:
					_fail("Track jacket bank did not follow a clear moving arc with fixed planted targets")
					return false
				var elbow_delta := outside_rig.get_bone_pose_rotation(1).get_euler().x - elbow.get_euler().x
				var weight := 0.0 if nearby else 0.55 + 0.45 * pow(sin(PI * phase), 2.0)
				if absf(elbow_delta - weight * 0.15) > 0.001 \
						or absf(upper.angle_to(outside_rig.get_bone_pose_rotation(0)) - weight * 0.215) > 0.003 \
						or inner_elbow != inside_rig.get_bone_pose_rotation(1) \
						or cap != outside_rig.get_bone_pose_rotation(2):
					_fail("Only the outer upper arm and elbow should flex on a clear moving corner")
					return false
				avatar.clear_curved_walk_arm()
				if upper != outside_rig.get_bone_pose_rotation(0) \
						or elbow != outside_rig.get_bone_pose_rotation(1):
					_fail("The corner layer must restore both swing rotations on release")
					return false
	if arcs != 2:
		_fail("Expected both directions of the production corner")
		return false
	print("GSA_OTA_TRACK_CORNER_BANK_PASS")
	print("GSA_OTA_TRACK_CORNER_ELBOW_PASS")
	return true


func _take_leg(key: Key, ticks: int) -> void:
	_key(key, true)
	for frame in ticks:
		await physics_frame
	_key(key, false)



func _verify_corner_support_blend(resident: Pedestrian) -> bool:
	var avatar: StreetHuman = resident._avatar
	var old_elapsed := resident._elapsed
	var checked := 0
	for index in resident._legs.size():
		var leg = resident._legs[index]
		if leg.corner_radius <= 0.0:
			continue
		var frame: Transform3D = resident.get_parent_node_3d().global_transform
		var first := (resident.variant + index) % 2
		var previous := 0.0
		var earlier := 0.0
		var maximum_kink := 0.0
		for sample in range(ceili(leg.turn_time * 120.0)):
			var dt := sample / 120.0
			var pivot: float = dt / leg.turn_time
			resident._sample_pose(leg.starts_at + leg.travel_time + dt)
			var drop := -avatar._leg_rig.position.y
			if sample >= 2:
				maximum_kink = maxf(maximum_kink, absf(drop - 2.0 * previous + earlier))
			earlier = previous
			previous = drop
			var step := mini(floori(pivot * 3.0), 2)
			var cycle := pivot * 3.0 - step
			var advance := smoothstep(0.0, 1.0, cycle)
			var degrees := [0.0, 0.0]
			match step:
				0:
					degrees[first] = 0.5 * advance
				1:
					degrees[first] = 0.5
					degrees[1 - first] = advance
				2:
					degrees[first] = 0.5 + 0.5 * advance
					degrees[1 - first] = 1.0
			for side in 2:
				var path_fraction: float = degrees[side]
				var turn := Basis(Vector3.UP, leg.heading + leg.turn_angle * path_fraction)
				var hip := avatar._hips[side].position
				var swing_side := 1 - first if step == 1 else first
				var swing_lift: float = 0.066 * pow(sin(PI * cycle), 2.0) if side == swing_side else 0.0
				var mark := Vector3(hip.x, StreetHuman.SOLE_HEIGHT + swing_lift, hip.z)
				var center: Vector3 = _reference_turn_point(leg, path_fraction)
				var target: Vector3 = frame * (center + turn * (mark * avatar.scale.x))
				# Do not trade planted contact or the swing arc for smoother hips.
				if avatar._ankles[side].global_position.distance_to(target) > 0.00003:
					_fail("Curved-turn blend disturbed the authored ankle anchor.")
					return false
		var limit := 0.0015 if leg.turn_angle > 0.0 else 0.0042
		if maximum_kink > limit:
			_fail("Curved-turn pelvis still snaps between reach constraints.")
			return false
		checked += 1
	resident._sample_pose(old_elapsed)
	if checked != 2:
		_fail("The curved-turn blend needs both travel directions.")
		return false
	print("GSA_OTA_TRACK_CORNER_SUPPORT_BLEND_PASS 2")
	return true
