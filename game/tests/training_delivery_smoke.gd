extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func _check_pose() -> void:
	var training := current_scene
	var pose: Camera3D = training._camera
	assert(is_instance_valid(pose) and pose.current)
	assert(pose.position == Vector3(training._east, 1.15, -training._north))
	assert(not training._idle_override)


func run() -> void:
	# Never read, overwrite or delete someone's ordinary and calm save slots.
	var scratch := OS.get_environment("GSA_OTA_PRACTICE_TEST_DATA")
	var save_root := ProjectSettings.globalize_path("user://").simplify_path()
	if scratch.is_empty() or not scratch.is_absolute_path() or not save_root.begins_with(scratch.path_join("godot/app_userdata/")):
		push_error("Practice replay requires isolated XDG data")
		quit(1)
		return
	for profile in ["ordinary", "calm"]:
		if FileAccess.file_exists("user://depot-%s.json" % profile):
			push_error("Practice replay requires unused save slots")
			quit(1)
			return
	change_scene_to_file("res://Title.tscn")
	await scene_changed
	for profile in ["ordinary","calm"]:
		var name: String = "Ordinary" if profile == "ordinary" else "Calm"
		current_scene.get_node("Center/Content/"+name).pressed.emit()
		await scene_changed
		# The scripted harness bypasses the idle optimization, but exercises
		# exactly the same camera and scientific path through both profiles.
		await ticks(2)
		_check_pose()
		for i in 5:
			await tap(KEY_SPACE)
			_check_pose()
			if i < 4:
				key(KEY_D,true)
				await ticks(30)
				key(KEY_D,false)
				await ticks(2)
		await tap(KEY_ENTER)
		assert(current_scene._job.inspect().ledger == 0)
		key(KEY_A,true)
		await ticks(60)
		key(KEY_A,false)
		key(KEY_S,true)
		await ticks(200)
		key(KEY_S,false)
		await ticks(2)
		await tap(KEY_SPACE)
		_check_pose()
		await tap(KEY_Q)
		await tap(KEY_ENTER)
		_check_pose()
		assert(current_scene._job.inspect().ledger== 400)
		await tap(KEY_ENTER)
		_check_pose()
		assert(current_scene._job.inspect().ledger== 400)
		await tap(KEY_ESCAPE)
		if current_scene == null or current_scene.name != &"Title": await scene_changed
		current_scene.get_node("Center/Content/"+name).pressed.emit()
		await scene_changed
		await ticks(2)
		_check_pose()
		assert(current_scene._job.inspect().ledger== 400)
		await tap(KEY_ESCAPE)
		if current_scene == null or current_scene.name != &"Title": await scene_changed
	print("GSA_OTA_PRACTICE_NUMERICAL_PASS")
	quit()
func ticks(n: int) -> void:
	for _i in n:
		await physics_frame
func tap(code: Key) -> void:
	key(code, true)
	await ticks(2)
	key(code, false)
	await ticks(2)
func key(code: Key, on: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()
