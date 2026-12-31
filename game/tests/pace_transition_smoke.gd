extends "res://tests/jog_stop_smoke.gd"
## Sweep pace-change phases with the production floor, camera and keyboard.
## Remove only moving traffic so the same diagonal stays clear in every trial.

const StreetHuman = preload("res://street/street_human.gd")
const AmbientTraffic = preload("res://street/ambient_car.gd")

func _run() -> void:
	if not await _live_sharp_pace_cut():
		return
	if not await _live_boot_edges():
		return
	if not await _live_swing_release():
		return
	if not await _live_recovery_floor():
		return
	if not await _live_opening_plant():
		return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Walker = current_scene.get_node("Walker")
	if not _verify_toe_brush(walker):
		return
	for actor in current_scene.get_children():
		if actor is AmbientTraffic:
			actor.queue_free()
	await physics_frame
	var camera := root.get_camera_3d()
	for start_walk in [false, true]:
		for kind in ["steady", "shift"]:
			var drift: Array[float] = []
			var held_glide: Array[float] = []
			var deepest := 0.0
			var swing := 0.0
			var min_speed := INF
			var max_speed := 0.0
			for run_ticks in range(30, 62):
				_press([KEY_D, KEY_W, KEY_SHIFT], false)
				Input.flush_buffered_events()
				walker.global_position = Vector3(-24.0, 0.902, 5.0)
				walker.velocity = Vector3.ZERO
				walker._stride = 0.0
				for reset in 32:
					await physics_frame
				if start_walk:
					_press([KEY_SHIFT], true)
					for preparation in 18:
						await physics_frame
				_press([KEY_D, KEY_W], true)
				Input.flush_buffered_events()
				for tick in run_ticks:
					await physics_frame
				var previous := _soles(walker)
				var previous_root := walker.global_position
				var previous_held := walker._shoe_held.duplicate()
				if kind == "shift":
					_press([KEY_SHIFT], not start_walk)
				for tick in 16:
					await physics_frame
					var speed := walker.global_position.distance_to(previous_root) * 60.0
					min_speed = minf(min_speed, speed)
					max_speed = maxf(max_speed, speed)
					previous_root = walker.global_position
					if not walker.is_on_floor() or walker.is_on_wall() or camera != root.get_camera_3d() or speed < 1.5:
						push_error("Pace study left clear movement: %s %s %d+%d %s speed %.3f" % [start_walk, kind, run_ticks, tick, walker.global_position, speed])
						quit(1)
						return
					var now := _soles(walker)
					var floor_y := walker._avatar.global_position.y
					for side in 2:
						var h := now[side].y - floor_y
						var old_h := previous[side].y - floor_y
						var dz := Vector2(now[side].x - previous[side].x, now[side].z - previous[side].z).length() * 1000.0
						deepest = minf(deepest, h * 1000.0)
						swing = maxf(swing, h * 1000.0)
						if h <= 0.013 and old_h <= 0.013:
							drift.append(dz)
							if previous_held[side] and walker._shoe_held[side]:
								held_glide.append(dz)
					previous = now
					previous_held = walker._shoe_held.duplicate()
			if drift.size() < 128 or held_glide.size() < 64:
				_fail("Not enough planted samples to measure the pace change")
				return
			held_glide.sort()
			var held_p95 := held_glide[floori(0.95 * (held_glide.size() - 1))]
			var held_max: float = held_glide.back()
			var label: String = ("walk" if start_walk else "jog") + "/" + kind
			print("%s: %.3f to %.3f m/s, lowest sole %.2f mm, stance slip p95 %.2f mm / max %.2f mm" %
				[label, min_speed, max_speed, deepest, held_p95, held_max])
			var steady_speed := 1.55 if start_walk else 4.50
			var speed_ok := absf(min_speed - steady_speed) < 0.008 and absf(max_speed - steady_speed) < 0.008
			if kind == "shift":
				speed_ok = absf(min_speed - 1.55) < 0.008 and absf(max_speed - 4.50) < 0.008
			var slip_ok := held_max < 0.5
			if kind == "shift":
				# A cap that only improves the median can cause an ugly
				# catch-up frame; keep both the tail and worst frame bounded.
				var directional_limit := 38.0 if start_walk else 44.0
				slip_ok = held_p95 < directional_limit and held_max < 61.0
			if not speed_ok or not slip_ok or deepest < -1.0 or swing < 90.0:
				_fail("Pace transition lost ground clearance or planted-foot continuity: " + label)
				return
	_press([KEY_D, KEY_W, KEY_SHIFT], false)
	print("GSA_OTA_PACE_SOLE_SETTLE_PASS")
	print("GSA_OTA_PACE_TRANSITION_PASS")
	quit()


func _verify_toe_brush(walker: Walker) -> bool:
	var at := Transform3D(Basis.IDENTITY, Vector3(1.0, 0.100, 2.0))
	var brush := walker._release_toe_brush(at, 0.0)
	var toe := brush * Walker.PACE_RELEASE_TOE
	var heel := brush * Walker.PACE_RELEASE_HEEL
	if not brush.origin.is_equal_approx(at.origin) or absf(toe.y - 0.004) > 0.00015 or heel.y < 0.030:
		_fail("Release brush lost its small toe clearance or moved the ankle")
		return false
	var high := Transform3D(Basis.IDENTITY, Vector3(1.0, 0.200, 2.0))
	if walker._release_toe_brush(high, 0.0) != high:
		_fail("Release brush must not force a high swing down to the pavement")
		return false
	print("GSA_OTA_PACE_TOE_BRUSH_PASS")
	return true


func _live_sharp_pace_cut() -> bool:
	# Stock button focus, traffic, and player physics for every replay.
	# Track the whole release, not only the frame where the sole is low.
	for scenario: Array in [[false, 43, KEY_D, 5, 0.150], [true, 53, KEY_A, 10, 0.235]]:
		var start_walk: bool = scenario[0]
		var turn: Key = scenario[2]
		var offset: int = scenario[3]
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		await process_frame
		if root.gui_get_focus_owner() != current_scene.get_node("Center/Content/Street"):
			_fail("Sharp pace cut could not use normal Title focus")
			return false
		_opening_title_key(true)
		await process_frame
		_opening_title_key(false)
		if current_scene == null or current_scene.name == &"Title":
			await scene_changed
		var walker: Walker = current_scene.get_node("Walker")
		var camera := root.get_camera_3d()
		if start_walk:
			_press([KEY_SHIFT], true)
			Input.flush_buffered_events()
			for tick in 18:
				await physics_frame
		_press([KEY_W], true)
		Input.flush_buffered_events()
		for tick: int in scenario[1]:
			await physics_frame
		var previous := _sharp_pace_sole_edges(walker)
		var worst := 0.0
		_press([KEY_SHIFT], not start_walk)
		Input.flush_buffered_events()
		for tick in 22:
			if tick == offset:
				_press([KEY_W], false)
				_press([turn], true)
				Input.flush_buffered_events()
			elif tick == offset + 10:
				_press([turn], false)
				Input.flush_buffered_events()
			await physics_frame
			if not walker.is_on_floor() or walker.is_on_wall() or root.get_camera_3d() != camera:
				_fail("Sharp pace cut left the normal camera or clear asphalt")
				return false
			var edges := _sharp_pace_sole_edges(walker)
			for edge in 4:
				var travel := edges[edge] - previous[edge]
				worst = maxf(worst, Vector2(travel.x, travel.z).length())
				if edges[edge].y < walker._avatar.global_position.y - 0.001:
					_fail("Sharp pace cut pressed a shoe edge through the asphalt")
					return false
			previous = edges
		_press([KEY_W, turn, KEY_SHIFT], false)
		Input.flush_buffered_events()
		if worst > float(scenario[4]):
			_fail("Sharp pace cut popped a shoe edge by %.1f mm" % [worst * 1000.0])
			return false
		print("Pace cut %s worst %.1f mm" % [str(scenario.slice(0, 4)), worst * 1000.0])
	print("GSA_OTA_SHARP_PACE_CUT_PASS")
	return true


func _sharp_pace_sole_edges(walker: Walker) -> PackedVector3Array:
	var edges := PackedVector3Array()
	for ankle: Node3D in walker._avatar._ankles:
		edges.append(ankle.to_global(Vector3(0.0, -StreetHuman.SOLE_HEIGHT, 0.069)))
		edges.append(ankle.to_global(Vector3(0.0, -StreetHuman.SOLE_HEIGHT, -0.183)))
	return edges


func _live_opening_plant() -> bool:
	# Enter normally and sample the vulnerable supporting-foot handoff on
	# the east crossing. Keep moving traffic, the default camera and the
	# production collision/query state.
	var new_plants := 0
	var max_ground_step := 0.0
	for lead: int in [43, 45, 46]:
		_press([KEY_D, KEY_SHIFT], false)
		Input.flush_buffered_events()
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		await process_frame
		await process_frame
		var focus := root.gui_get_focus_owner()
		if focus == null or focus.name != "Street":
			_fail("The pace witness lost the supported title entry")
			return false
		_opening_title_key(true)
		Input.flush_buffered_events()
		await process_frame
		_opening_title_key(false)
		Input.flush_buffered_events()
		await scene_changed
		var walker: Walker = current_scene.get_node("Walker")
		var camera := root.get_camera_3d()
		_press([KEY_SHIFT], true)
		Input.flush_buffered_events()
		for i in range(18):
			await physics_frame
		_press([KEY_D], true)
		Input.flush_buffered_events()
		for i in range(lead):
			await physics_frame
		var toes := _opening_toes(walker)
		var held: Array = walker._shoe_held.duplicate()
		_press([KEY_SHIFT], false)
		Input.flush_buffered_events()
		for k in range(18):
			await physics_frame
			if not walker.is_on_floor() or walker.is_on_wall() or root.get_camera_3d()!=camera:
				_fail("Opening-plant witness left the normal camera or clear crossing")
				return false
			var next := _opening_toes(walker)
			for side in range(2):
				var road_y := walker._avatar.global_position.y
				if next[side].y < road_y - 0.001:
					_fail("The toe entered the floor during the opening plant")
					return false
				if held[side] or not walker._shoe_held[side] or maxf(toes[side].y,next[side].y)>road_y+0.013:
					continue
				var ground_step := Vector2(next[side].x-toes[side].x,next[side].z-toes[side].z).length()
				max_ground_step = maxf(ground_step,max_ground_step)
				new_plants += 1
			toes = next
			held = walker._shoe_held.duplicate()
		_press([KEY_D, KEY_SHIFT], false)
		Input.flush_buffered_events()
	if new_plants < 3 or max_ground_step >= 0.069:
		_fail("Newly planted toe hopped during walk to jog: %.2f mm across %d near-road acquisitions" %
			[max_ground_step * 1000.0,new_plants])
		return false
	print("GSA_OTA_OPENING_PACE_PLANT_PASS %.2f mm across %d near-road acquisitions" %
		[max_ground_step * 1000.0,new_plants])
	return true


func _live_boot_edges() -> bool:
	# The longest pitched toe reaches the asphalt before the sole centre.
	# Replay the ordinary release phase without moving the collision capsule.
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var walker: Walker = current_scene.get_node("Walker")
	var camera := root.get_camera_3d()
	_press([KEY_W], true)
	Input.flush_buffered_events()
	for frame in 100:
		await physics_frame
	_press([KEY_SHIFT], true)
	Input.flush_buffered_events()
	var lowest := 0.0
	for frame in 18:
		await physics_frame
		if not walker.is_on_floor() or walker.is_on_wall() or root.get_camera_3d() != camera:
			_fail("The boot-edge witness left the unobstructed street camera")
			return false
		for shoe: MeshInstance3D in walker._avatar._shoes:
			var floor_y: float = walker._avatar.global_position.y
			var vertices: PackedVector3Array = shoe.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				lowest = minf(lowest, shoe.to_global(vertex).y - floor_y)
	_press([KEY_W, KEY_SHIFT], false)
	Input.flush_buffered_events()
	if lowest < -0.001:
		_fail("The rendered boot pierced the asphalt by %.2f mm" % [-lowest * 1000.0])
		return false
	print("GSA_OTA_VISIBLE_BOOT_EDGE_PASS %.3f mm lowest visible vertex" % [lowest * 1000.0])
	return true


func _live_swing_release() -> bool:
	# The second airborne sample is a fast, near-ground advance at this
	# ordinary pace-change phase. Verify its visible heel and descent in
	# front and profile, without relocating the player or muting traffic.
	const HEEL_POINT := Vector3(0, -StreetHuman.SOLE_HEIGHT, 0.069)
	for direction: Key in [KEY_W, KEY_D]:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		current_scene.get_node("Center/Content/Street").pressed.emit()
		await scene_changed
		var walker: Walker = current_scene.get_node("Walker")
		var camera := root.get_camera_3d()
		_press([direction], true)
		Input.flush_buffered_events()
		for frame in 88:
			await physics_frame
		_press([KEY_SHIFT], true)
		Input.flush_buffered_events()
		var shoe: MeshInstance3D = walker._avatar._shoes[1]
		var arrivals := PackedVector3Array()
		var floors := PackedFloat32Array()
		for frame in 5:
			await physics_frame
			if not walker.is_on_floor() or walker.is_on_wall() or root.get_camera_3d() != camera:
				_fail("The release witness did not stay on the ordinary walking camera and pavement")
				return false
			arrivals.append(shoe.to_global(HEEL_POINT))
			floors.append(walker._avatar.global_position.y)
		_press([direction, KEY_SHIFT], false)
		Input.flush_buffered_events()
		var clearance := arrivals[2].y - floors[2]
		var recovery := Vector2(arrivals[4].x - arrivals[3].x, arrivals[4].z - arrivals[3].z).length()
		if clearance < 0.021 or clearance > 0.035 or recovery > 0.104:
			_fail("The swinging heel skimmed or caught up: %.2f mm above road, %.2f mm recovery" %
				[clearance * 1000.0, recovery * 1000.0])
			return false
	print("GSA_OTA_PACE_SWING_RELEASE_PASS")
	return true


func _opening_title_key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ENTER
	event.physical_keycode = KEY_ENTER
	event.pressed = pressed
	Input.parse_input_event(event)


func _opening_toes(walker: Walker) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for ankle: Node3D in walker._avatar._ankles:
		result.append(ankle.to_global(Vector3(0,-StreetHuman.SOLE_HEIGHT,-0.147)))
	return result


func _live_recovery_floor() -> bool:
	# These two phases start at the ordinary title spawn, use only keys
	# and acquire a support during opposite sides of the jog-to-walk blend.
	var support_samples := 0
	var minimum := 0.0
	for lead: int in [36, 52]:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		current_scene.get_node("Center/Content/Street").pressed.emit()
		await scene_changed
		var walker: Walker = current_scene.get_node("Walker")
		var camera := root.get_camera_3d()
		for preparation in 26:
			await physics_frame
		_press([KEY_D], true)
		Input.flush_buffered_events()
		for tick in lead:
			await physics_frame
		_press([KEY_SHIFT], true)
		Input.flush_buffered_events()
		var prior_hold := [false, false]
		for tick in 25:
			await physics_frame
			if not walker.is_on_floor() or walker.is_on_wall() or camera != root.get_camera_3d():
				_fail("Pace floor audit left its unobstructed title route")
				return false
			var stance := lerpf(walker._avatar.JOG_STANCE, walker._avatar.STANCE_FRACTION,
				walker._pace_weight())
			var soles := _soles(walker)
			for side in 2:
				var phase := fposmod(walker._stride / walker._player_cycle() + 0.5 * side, 1.0)
				var held: bool = walker._shoe_held[side] and phase < stance * walker.SUPPORT_RELEASE_PHASE
				if prior_hold[side] and held and walker._pace_recovery <= 0.0:
					var sole := soles[side]
					var ray := PhysicsRayQueryParameters3D.create(
						Vector3(sole.x, 0.30, sole.z), Vector3(sole.x, -0.30, sole.z))
					ray.exclude = [walker.get_rid()]
					var hit := walker.get_world_3d().direct_space_state.intersect_ray(ray)
					if hit.is_empty() or absf(hit.position.y) > 0.001:
						_fail("Expected flat asphalt below the supported boot")
						return false
					var clearance := sole.y - float(hit.position.y)
					minimum = minf(minimum, clearance)
					if clearance < -0.003:
						_fail("Pace recovery expired into a below-asphalt plant: %d+%d foot %d sank %.2f mm"
							% [lead, tick, side, -clearance * 1000.0])
						return false
					support_samples += 1
				prior_hold[side] = held
		_press([KEY_D, KEY_SHIFT], false)
		Input.flush_buffered_events()
	if support_samples < 6:
		_fail("Expected late fully planted samples on both title-route phases")
		return false
	print("Pace recovery handoff: %d strict support samples, %.2f mm minimum sole-to-road gap."
		% [support_samples, minimum * 1000.0])
	print("GSA_OTA_PACE_RECOVERY_FLOOR_PASS")
	return true


func _fail(reason: String) -> void:
	_press([KEY_D, KEY_W, KEY_SHIFT], false)
	push_error(reason)
	quit(1)
