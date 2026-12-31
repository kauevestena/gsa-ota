extends SceneTree
const Job=preload("res://training/facade_job.gd")
const Contract=preload("res://science/facade_contract.gd")
const Capture=preload("res://science/facade_capture.gd")
func _initialize() -> void:
	run.call_deferred()
func _check_pose() -> void:
	var training := current_scene
	var pose: Camera3D = training._camera
	assert(is_instance_valid(pose) and pose.current)
	assert(pose.position == Vector3(training._east, 1.15, -training._north))
	assert(not training._idle_override)
	_assert_save_bytes(training._job._session)


func _assert_save_bytes(session: RefCounted) -> void:
	assert(session.save_json() == Contract._encode_save(session.is_settled(),session._observations))


func _check_save_cache() -> void:
	var session := Contract.new()
	_assert_save_bytes(session)
	for index in 120:
		var feature: String = Contract.FEATURES[index % 3]
		var station := [sin(index * 0.57) * 2.7, 4.8 + 0.00357 * index, 0.33]
		var record := Capture.capture("image-%03d-\"é-水" % index, feature, Job.SCENE[feature],
			station, [0.0, 0.0, 0.0], 1810000000.0 + index * 0.27127)
		assert(session.submit(record) == "accepted")
		if index % 3 == 2:
			_assert_save_bytes(session)
	var saved := session.save_json()
	var rollback := session.settlement_rollback()
	assert(session.settle("approved") == "approved")
	_assert_save_bytes(session)
	rollback.call()
	assert(session.save_json() == saved)
	# Restoring different records and rolling back a new capture both reset
	# the cached prefix. Unknown extension fields still follow canonical JSON.
	var other := Contract.new()
	assert(other.restore_json(saved))
	_assert_save_bytes(other)
	assert(other.restore_json(Contract.new().save_json()))
	var undo := other.capture_rollback()
	var extra := Capture.capture("extra", "facade-a", Job.SCENE["facade-a"],
		[0.0,4.8,0.33], [0.0,0.0,0.0], 1810000000.0)
	extra["notes"] = {"optional": "quote \" and emoji 😀"}
	assert(other.submit(extra) == "accepted")
	_assert_save_bytes(other)
	assert(undo.call())
	_assert_save_bytes(other)
	assert(other.save_json() == Contract.new().save_json())
	# Large IDs remain valid and exact, but cannot grow the retained prefix.
	for i in 3:
		var first := Capture.capture("first-%d" % i, "facade-a", Job.SCENE["facade-a"],
			[0.0,4.8,0.33], [0.0,0.0,0.0], 1810000000.0)
		assert(other.submit(first) == "accepted")
	_assert_save_bytes(other)
	assert(other._save_prefix.is_empty())
	var long_id := Capture.capture("a".repeat(Contract.SAVE_PREFIX_CHAR_LIMIT + 1),
		"facade-a", Job.SCENE["facade-a"], [0.0,4.8,0.33], [0.0,0.0,0.0], 1810000000.0)
	assert(other.submit(long_id) == "accepted")
	_assert_save_bytes(other)
	assert(not other._save_cache_eligible and other._save_prefix.is_empty())



func _check_dense_parallax() -> bool:
	# Walking straight toward a panel changes range, but not enough angle
	# to triangulate. Test both an incremental fit and a fresh saved fit.
	var session := Contract.new()
	var feature := "facade-b"
	for i in Contract.MAX_OBSERVATIONS - 1:
		var north := lerpf(-5.0, 4.5, float(i) / (Contract.MAX_OBSERVATIONS - 2))
		var record := Capture.capture("range-%d" % i, feature, Job.SCENE[feature],
			[0.0, north, 1.15], [0.0, 0.0, 0.0], float(i))
		assert(session.submit(record) == "accepted")
	var product := session.process()
	assert(product.qualified == Contract.MAX_OBSERVATIONS - 1 and product.points.is_empty())
	var resumed := Contract.new()
	assert(resumed.restore_json(session.save_json()))
	assert(resumed.process() == product)

	# A later side view supplies real parallax; do not skip its fit or
	# mutate the saved measurements when discarding the earlier pairs.
	var side := Capture.capture("side", feature, Job.SCENE[feature],
		[4.5, 3.0, 1.15], [0.0, 0.0, 0.0], float(Contract.MAX_OBSERVATIONS))
	assert(session.submit(side) == "accepted")
	assert(resumed.submit(side) == "accepted")
	var fitted := session.process()
	assert(resumed.process() == fitted)
	_assert_save_bytes(session)
	_assert_save_bytes(resumed)
	assert(fitted.qualified == Contract.MAX_OBSERVATIONS and fitted.points.size() == 1)
	var point: Array = fitted.points[feature]
	for axis in 3:
		assert(is_equal_approx(point[axis], Job.SCENE[feature][axis]))
	return true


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
	_check_save_cache()
	if not _check_dense_parallax():
		quit(1)
		return
	print("GSA_OTA_PRACTICE_SAVE_BYTES_PASS")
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
