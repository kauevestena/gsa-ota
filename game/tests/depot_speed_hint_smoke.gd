extends SceneTree
const SurveyCar = preload("res://street/survey_car.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	current_scene.get_node("Center/Content/Street").pressed.emit()
	await scene_changed
	var world := current_scene
	var car: SurveyCar = world.get_node("SurveyCar")
	var controls: Label = world.get_node("HUD/Controls")
	var label: Label = world.get_node("HUD/Driving")
	car.occupied = true
	for sample in [[0.0, 0], [10.49, 10], [-10.49, 10], [-10.51, 11], [10.51, 11], [0.0, 0]]:
		car.speed = sample[0] / 3.6
		world._physics_process(0.0)
		if label.text != "E  Exit at a stop   ·   %d km/h" % sample[1] or not controls.text.contains("WASD  Drive"):
			return _fail("The driving hint lost its rounded, unsigned speed or controls")
	world._boarding_blocked_hint = 1.0
	world._physics_process(0.0)
	if label.text != "Both doors are blocked.":
		return _fail("The cached speed must not mask an unavailable exit")
	world._boarding_blocked_hint = 0.0
	world._physics_process(0.0)
	if label.text != "E  Exit at a stop   ·   0 km/h":
		return _fail("The existing speed did not reappear after the obstruction cleared")
	car.occupied = false
	# This direct HUD probe runs outside the physics callback. Put the
	# walker out of door range so it never enters the live ray test here.
	world.get_node("Walker").global_position = car.global_position + Vector3(12, 0, 0)
	world._physics_process(0.0)
	if not controls.text.contains("WASD  Jog") or label.text.contains("km/h"):
		return _fail("Leaving the car did not restore the walking hint")
	car.occupied = true
	world._physics_process(0.0)
	if label.text != "E  Exit at a stop   ·   0 km/h":
		return _fail("Reboarding at the same speed lost the driving hint")
	print("GSA_OTA_DEPOT_SPEED_HINT_PASS")
	quit(0)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
