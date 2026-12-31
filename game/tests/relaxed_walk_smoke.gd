extends SceneTree
## Optional slow on-foot movement must not trade control for grounded feet.
const Walker = preload("res://street/walker.gd")
const StreetHuman = preload("res://street/street_human.gd")
const PACE := 1.55
var _capture := OS.get_environment("GSA_OTA_STREET_CAPTURE")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Walker = current_scene.get_node("Walker")
	var camera := root.get_camera_3d()
	if DisplayServer.get_name() == "headless":
		_capture = ""
	walker.global_position = Vector3(-24.0, 0.90, 14.0)
	for tick in 16:
		await physics_frame
	_key(KEY_SHIFT, true)
	_key(KEY_W, true)
	for tick in 42:
		await physics_frame
	var previous := walker.global_position
	var walked := 0.0
	var lift := 0.0
	var drift := 0.0
	var contacts := 0
	var head_roll_squared := 0.0
	var chest_roll_squared := 0.0
	var prior := _soles(walker)
	var prior_held := [false, false]
	for tick in 102:
		await physics_frame
		var samples := _soles(walker)
		var head_roll := asin(clampf(walker._avatar._head_pivot.global_basis.x.normalized().y, -1.0, 1.0))
		var chest_roll := asin(clampf(walker._avatar._body.global_basis.x.normalized().y, -1.0, 1.0))
		head_roll_squared += head_roll * head_roll
		chest_roll_squared += chest_roll * chest_roll
		walked += previous.distance_to(walker.global_position)
		var floor_y := walker.global_position.y + walker._avatar.position.y
		for side in 2:
			var planted: bool = walker._shoe_held[side] and samples[side].y - floor_y < 0.011
			if prior_held[side] and planted:
				drift = maxf(drift, samples[side].distance_to(prior[side]))
				contacts += 1
			prior_held[side] = planted
			lift = maxf(lift, samples[side].y - floor_y)
		previous = walker.global_position
		prior = samples
		if not _capture.is_empty() and tick in [47, 55]:
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(_capture.path_join("relaxed-walk-%d.png" % tick)) != OK:
				push_error("Could not save the relaxed walk from the production camera")
				quit(1)
				return
	var pace := walked * 60.0 / 102.0
	print("Relaxed straight walk: %.3f m/s, %.3f mm max consecutive held drift, %.1f mm clearance, %d samples." %
		[pace, drift * 1000.0, lift * 1000.0, contacts])
	_key(KEY_W, false)
	_key(KEY_D, true)
	var cut_at := walker.global_position
	var cut_previous := cut_at
	var first_dx := 0.0
	var held_after := 0
	for tick in 18:
		await physics_frame
		var dx := walker.global_position.x - cut_previous.x
		if first_dx == 0.0 and dx > 0.0001:
			first_dx = dx
		if dx > 0.0001 and (walker._shoe_held[0] or walker._shoe_held[1]):
			held_after += 1
		cut_previous = walker.global_position
	print("90° cut: first movement %.2f mm, total %.3f m, %d held ticks." %
		[first_dx * 1000.0, walker.global_position.x - cut_at.x, held_after])
	_key(KEY_D, false)
	_key(KEY_SHIFT, false)
	if absf(pace - PACE) > 0.03 or drift > 0.003 or lift < 0.070 or lift > 0.16 or contacts < 34 or \
			absf(first_dx - PACE / 60.0) > 0.003 or held_after < 3 or camera != root.get_camera_3d():
		push_error("Relaxed walking needs a steadier planted step without delaying direction changes")
		quit(1)
		return
	var head_rms := sqrt(head_roll_squared / 102.0)
	var chest_rms := sqrt(chest_roll_squared / 102.0)
	if chest_rms < 0.02 or head_rms < 0.20 * chest_rms or head_rms > 0.55 * chest_rms:
		push_error("Relaxed head should retain a little sway without rolling with the chest")
		quit(1)
		return
	print("GSA_OTA_SURVEYOR_WALK_LEVEL_HEAD_PASS %.2f / %.2f degrees RMS" %
		[rad_to_deg(head_rms), rad_to_deg(chest_rms)])
	if not await _probe_pace_switches(walker) or not await _probe_steering(walker):
		quit(1)
		return
	if not _check_surveyor_elbow_lag(walker):
		quit(1)
		return
	if not await _check_surveyor_standing_arm(walker, camera):
		quit(1)
		return
	print("GSA_OTA_RELAXED_WALK_PASS")
	quit()


func _check_surveyor_standing_arm(walker: Walker, camera: Camera3D) -> bool:
	# Ordinary walk/release/restart on a clear patch. Sample before the
	# optional longer-idle gestures and keep the production camera active.
	walker.global_position = Vector3(-24.0, 0.90, 14.0)
	for tick in 24:
		await physics_frame
	_key(KEY_W, true)
	for tick in 40:
		await physics_frame
	_key(KEY_W, false)
	for tick in 55:
		await physics_frame
	var rig := walker._avatar
	var left := rig._arm_rigs[0].get_bone_pose_rotation(1).get_angle()
	var relaxed := rig._arm_rigs[1].get_bone_pose_rotation(1).get_angle()
	var start := walker.global_position
	var feet := _soles(walker)
	for tick in 10:
		await physics_frame
	if not walker.is_on_floor() or camera != root.get_camera_3d() or \
			left < 0.09 or left > 0.12 or relaxed < 0.25 or relaxed > 0.33 or \
			start.distance_to(walker.global_position) > 0.001 or feet[0].distance_to(_soles(walker)[0]) > 0.002 or \
			feet[1].distance_to(_soles(walker)[1]) > 0.002:
		push_error("The idle right arm needs a relaxed bend with a fixed stance; got %.3f / %.3f rad." % [left, relaxed])
		return false
	_key(KEY_W, true)
	await physics_frame
	var first_move := walker.global_position.distance_to(start)
	await physics_frame
	first_move = maxf(first_move, walker.global_position.distance_to(start))
	for tick in 18:
		await physics_frame
	var resumed := rig._arm_rigs[1].get_bone_pose_rotation(1)
	_key(KEY_W, false)
	walker._sample_player_gait(1.0)
	var intended := rig._arm_rigs[1].get_bone_pose_rotation(1)
	if first_move < 0.07 or not walker.is_on_floor() or camera != root.get_camera_3d() or \
			walker._gait < 0.99 or not resumed.is_equal_approx(intended):
		push_error("The standing arm must yield to the authored jog without an input delay or camera change.")
		return false
	print("GSA_OTA_SURVEYOR_STANDING_ARM_PASS %.3f rad; ordinary restart" % relaxed)
	return true


func _check_surveyor_elbow_lag(walker: Walker) -> bool:
	# Independently sample a full gait cycle after the live route. The
	# centroids cover the whole swing, including the flattened peak.
	var model: StreetHuman = walker._avatar
	var span := 0.90 + float(model.variant % 5) * 0.025
	for side in 2:
		var shoulder_phase := Vector2.ZERO
		var elbow_phase := Vector2.ZERO
		var peak := 0.0
		for frame in 96:
			var phase := TAU * float(frame) / 96.0
			var clock := Vector2(cos(phase), sin(phase))
			model.walk(span * float(frame) / 96.0, 1.0)
			shoulder_phase += clock * maxf(0.0, model._shoulders[side].rotation.x)
			var elbow := model._arm_rigs[side].get_bone_pose_rotation(1).get_angle()
			elbow_phase += clock * maxf(0.0, elbow - 0.10)
			peak = maxf(peak, elbow)
		var lag := angle_difference(shoulder_phase.angle(), elbow_phase.angle())
		if lag < 0.29 or lag > 0.55 or peak < 0.28 or peak > 0.33:
			push_error("Surveyor elbow lost its modest trailing swing: lag %.3f, peak %.3f." % [lag, peak])
			return false
		model.walk(0.0, 0.0)
		if absf(model._arm_rigs[side].get_bone_pose_rotation(1).get_angle() - 0.10) > 0.001:
			push_error("The walking-only elbow follow-through leaked into the resting pose")
			return false
	print("GSA_OTA_SURVEYOR_WALK_ELBOW_LAG_PASS")
	return true


func _probe_pace_switches(walker: Walker) -> bool:
	var biggest := 0.0
	var planted_drift := 0.0
	var support_samples := 0
	for offset in range(0, 19, 3):
		walker.global_position = Vector3(-24.0, 0.90, 14.0)
		for tick in 24:
			await physics_frame
		_key(KEY_W, true)
		for tick in 36 + offset:
			await physics_frame
		for slow in [true, false]:
			var last := _soles(walker)
			var before := walker.global_position
			var jumps := 0.0
			var held := [_held(walker, 0), _held(walker, 1)]
			_key(KEY_SHIFT, slow)
			for tick in 16:
				await physics_frame
				var current := _soles(walker)
				for side in 2:
					var distance := current[side].distance_to(last[side])
					jumps = maxf(jumps, distance)
					var planted := _held(walker, side)
					if held[side] and planted:
						planted_drift = maxf(planted_drift, distance)
						support_samples += 1
					held[side] = planted
				last = current
			var settle := walker.global_position
			for tick in 12:
				await physics_frame
			var speed := (settle.z - walker.global_position.z) * 5.0
			print("%s / phase offset %d: speed %.3f m/s, worst shoe delta %.1f mm, transition movement %.3f m." %
				["relax" if slow else "jog", offset, speed, jumps * 1000.0, before.z - settle.z])
			if absf(speed - (PACE if slow else Walker.WALK_SPEED)) > 0.04:
				push_error("Expected steady pace after releasing or pressing Shift")
				return false
			biggest = maxf(biggest, jumps)
		_key(KEY_W, false)
	print("Pace transition: %.2f mm max drift over %d planted samples." %
		[planted_drift * 1000.0, support_samples])
	if biggest >= 0.155 or planted_drift > 0.006 or support_samples < 24:
		push_error("Pace change visibly popped or dragged a supporting shoe")
		return false
	return true


func _held(walker: Walker, side: int) -> bool:
	var phase := fposmod(walker._stride / walker._player_cycle() + 0.5 * side, 1.0)
	var stance := lerpf(StreetHuman.JOG_STANCE, StreetHuman.STANCE_FRACTION, walker._pace_weight())
	return walker._shoe_held[side] and phase < 0.73 * stance


func _probe_steering(walker: Walker) -> bool:
	# Test the facade contact, then an immediate reversal with quick
	# Shift releases/re-presses, without delaying longitudinal control.
	walker.global_position = Vector3(-14.35, 0.90, 5.0)
	for tick in 18:
		await physics_frame
	_key(KEY_D, true)
	_key(KEY_SHIFT, true)
	_key(KEY_W, true)
	for tick in 48:
		await physics_frame
	var at := walker.global_position
	var contact_ticks := 0
	for tick in 42:
		await physics_frame
		contact_ticks += int(walker.is_on_wall() and walker.is_on_floor())
	var speed := (at.z - walker.global_position.z) * 60.0 / 42.0
	_key(KEY_W, false)
	_key(KEY_S, true)
	var before := walker.global_position
	var reversal := 0.0
	var held_before_switch := 0
	for tick in 24:
		await physics_frame
		match tick:
			3: _key(KEY_SHIFT, false)
			6: _key(KEY_SHIFT, true)
		var step := walker.global_position.z - before.z
		if is_zero_approx(reversal) and step > 0.0001:
			reversal = step
		held_before_switch += int(walker._shoe_held[0] or walker._shoe_held[1])
		before = walker.global_position
	_key(KEY_D, false)
	_key(KEY_S, false)
	# Let both boots settle with the slower pace still selected.
	for tick in 30:
		await physics_frame
	var anchor := walker.global_position
	var shoes := _soles(walker)
	for tick in 12:
		await physics_frame
	_key(KEY_SHIFT, false)
	var settled := _soles(walker)
	var drift := maxf(shoes[0].distance_to(settled[0]), shoes[1].distance_to(settled[1]))
	print("Facade walk: %.3f m/s, %d grounded wall ticks; 180° reverse %.2f mm; %d held after reverse; %.2f mm idle drift." %
		[speed, contact_ticks, reversal * 1000.0, held_before_switch, drift * 1000.0])
	if absf(speed - PACE / sqrt(2.0)) > 0.04 or contact_ticks != 42 or \
			absf(reversal - PACE / sqrt(2.0) / 60.0) > 0.003 or held_before_switch < 4 or \
			drift > 0.002 or anchor.distance_to(walker.global_position) > 0.002:
		push_error("Relaxed steering changed collision, reversal or grounded idle")
		return false
	return true


func _soles(walker: Walker) -> PackedVector3Array:
	var points := PackedVector3Array()
	for ankle: Node3D in walker._avatar._ankles:
		points.append(ankle.to_global(Vector3.DOWN * StreetHuman.SOLE_HEIGHT))
	return points


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
