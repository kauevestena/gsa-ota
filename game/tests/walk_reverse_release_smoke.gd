extends SceneTree

const Walker = preload("res://street/walker.gd")
const StreetHuman = preload("res://street/street_human.gd")
const HEEL := Vector3(0, -StreetHuman.SOLE_HEIGHT, 0.069)
const TOE := Vector3(0, -StreetHuman.SOLE_HEIGHT, -0.183)
# Exact stock keyboard traces showed peaks of roughly .289, .204, and .204 m.
# A single uniform limit would penalize the earlier stance phase differently.
const RELEASE_LIMITS := {40: 0.195, 58: 0.175, 76: 0.175}

func _initialize() -> void:
	_run.call_deferred()

func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _run() -> void:
	for phase in [40,58,76]:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		var button := current_scene.get_node("Center/Content/Street") as Button
		button.pressed.emit()
		await scene_changed
		var w := current_scene.get_node("Walker") as Walker
		_key(KEY_SHIFT, true)
		_key(KEY_W, true)
		for i in phase:
			await physics_frame
		if w._walk_reverse_time != 0.0:
			_fail("Straight walking armed a turn release")
			return
		_key(KEY_W, false)
		_key(KEY_S, true)
		var peak := 0.0
		var held_overlays := 0
		for i in 18:
			var prior: Array[Transform3D] = []
			for s: Node3D in w._avatar._shoes:
				prior.append(s.global_transform)
			await physics_frame
			for side in 2:
				var pose: Transform3D = w._avatar._shoes[side].global_transform
				peak = maxf(peak, maxf((pose*HEEL).distance_to(prior[side]*HEEL), (pose*TOE).distance_to(prior[side]*TOE)))
				if w._walk_reverse_release[side] != null and w._avatar._cut_display[side]:
					held_overlays += 1
					if minf((pose*HEEL).y, (pose*TOE).y) < w._avatar.global_position.y-0.002:
						_fail("Released sole went through the level road")
						return
		_key(KEY_S, false)
		_key(KEY_SHIFT, false)
		if peak > RELEASE_LIMITS[phase] or held_overlays == 0:
			_fail("Released foot missed the movement envelope: %d, %.3f m" % [phase, peak])
			return
	print("GSA_OTA_WALK_REVERSAL_DISPLAY_PASS 3")
	quit()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
