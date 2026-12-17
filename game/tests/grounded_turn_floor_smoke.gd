extends "res://tests/player_turn_look_smoke.gd"

const Human = preload("res://street/street_human.gd")
const EDGE_HEEL := Vector3(0.0, -Human.SOLE_HEIGHT, 0.069)
const EDGE_TOE := Vector3(0.0, -Human.SOLE_HEIGHT, -0.183)

func _run() -> void:
	for scenario: String in ["ordinary", "diagonal", "reverse", "quarter", "stop", "steep"]:
		change_scene_to_file("res://Title.tscn")
		await scene_changed
		var start: Button = current_scene.get_node("Center/Content/Street")
		start.grab_focus()
		await process_frame
		var enter := InputEventKey.new()
		enter.keycode = KEY_ENTER
		enter.physical_keycode = KEY_ENTER
		enter.pressed = true
		Input.parse_input_event(enter)
		await process_frame
		var released := enter.duplicate() as InputEventKey
		released.pressed = false
		Input.parse_input_event(released)
		for i in 30:
			if current_scene != null and current_scene.has_node("Walker"):
				break
			await process_frame
		var walker := current_scene.get_node_or_null("Walker")
		if walker == null:
			_fail("Expected ordinary keyboard entry to reach the Depot walker.")
			return
		if scenario == "steep":
			_add_ramp()
			walker.global_position.y = 2.0
			for i in 45:
				await physics_frame
		_key(KEY_SHIFT, true)
		_key(KEY_W, true)
		for i in 55:
			await physics_frame
		_key(KEY_W, false)
		var next := KEY_W if scenario == "ordinary" else KEY_S
		if scenario in ["quarter", "diagonal"]:
			next = KEY_D
		if scenario == "diagonal":
			_key(KEY_W, true)
		_key(next, true)
		var minimum := INF
		var used := 0
		var steep_ground := 0
		for i in 40:
			if i == 14 and scenario == "stop":
				_key(KEY_S, false)
			await physics_frame
			var avatar: Node3D = walker._avatar
			if walker.is_on_floor() and walker.get_floor_normal().dot(Vector3.UP) < 0.98:
				steep_ground += 1
			for side in 2:
				var shoe: MeshInstance3D = avatar._shoes[side]
				var heel := shoe.global_transform * EDGE_HEEL
				var toe := shoe.global_transform * EDGE_TOE
				minimum = minf(minimum, minf(heel.y, toe.y) - avatar.global_position.y)
				if avatar._cut_display[side]:
					used += 1
		_key(next, false)
		_key(KEY_W, false)
		_key(KEY_SHIFT, false)
		if scenario in ["reverse", "quarter", "stop"] and (minimum < -0.002 or used == 0):
			_fail("A grounded walking pivot must not leave the sole below the road: " + scenario)
			return
		if scenario in ["ordinary", "diagonal"] and used != 0:
			_fail("A straight or diagonal walk should not receive the pivot guard.")
			return
		if scenario == "steep" and (steep_ground < 30 or used != 0):
			_fail("A steep slope should retain its existing shoe pose.")
			return
	print("GSA_OTA_GROUNDED_QUARTER_TURN_FLOOR_PASS")
	print("GSA_OTA_GROUNDED_TURN_FLOOR_PASS")
	quit()


func _add_ramp() -> void:
	# Dedicated negative-control fixture; not a change to playable scenery.
	var body := StaticBody3D.new()
	body.position = Vector3(-20.0, 0.38, 22.0)
	body.rotation.x = 0.33
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 0.25, 7.0)
	collider.shape = box
	body.add_child(collider)
	current_scene.add_child(body)
