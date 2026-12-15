extends SceneTree
## Run the shared inputs against the story save and delivery service. The
## fixture's QC bit exists only in this test adapter; no UI can supply it.

const Campaign := preload("res://campaign/hist_01.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4:
		_fail("Usage: inputs.json results.json revision isolated_slot_directory")
		return
	var input_path := args[0]
	var inputs: Variant = JSON.parse_string(FileAccess.get_file_as_string(input_path))
	if not inputs is Dictionary or inputs.get("suite") != "hist-01-progression/0.1.0":
		_fail("Unexpected progression inputs")
		return
	var directory := args[3]
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		_fail("Cannot create isolated story slots")
		return
	var probes := {}
	for variant: String in inputs.variants:
		var path := directory.path_join("%s-story.json" % variant)
		if FileAccess.file_exists(path):
			_fail("Replay requires fresh story slots")
			return
		var campaign := Campaign.open_slot(path, variant, _fixture_validator)
		if campaign == null:
			_fail("Cannot open a fresh story slot")
			return
		var result := {}
		for step: Dictionary in inputs.steps:
			var snapshot: Dictionary
			match step.op:
				"inspect":
					snapshot = campaign.inspect()
				"training_settled":
					snapshot = campaign.training_settled()
				"start":
					snapshot = campaign.start()
				"skip_scene":
					snapshot = campaign.skip_scene()
				"deliver":
					snapshot = campaign.deliver(step.contract, {"fixture_qc_pass": step.qc_pass})
				"reload":
					campaign = null
					campaign = Campaign.open_slot(path, variant, _fixture_validator)
					if campaign == null:
						_fail("Cannot reload previously written story state")
						return
					snapshot = campaign.snapshot("restored")
				_:
					_fail("Unknown progression probe: %s" % step.op)
					return
			result[step.probe] = snapshot
		probes[variant] = result
	if not _check_failure_paths(directory):
		return
	var evidence := {
		"suite": inputs.suite,
		"implementation": "gsa-ota",
		"revision": args[2],
		"runtime": Engine.get_version_info().string,
		"input_sha256": FileAccess.get_sha256(input_path),
		"probes": probes,
	}
	var output := FileAccess.open(args[1], FileAccess.WRITE)
	if output == null:
		_fail("Cannot open progression evidence output")
		return
	output.store_string(JSON.stringify(evidence, "  ") + "\n")
	output.flush()
	var code := output.get_error()
	output.close()
	if code != OK:
		_fail("Cannot write progression evidence")
		return
	quit()


func _fixture_validator(product: Dictionary) -> bool:
	return product.get("fixture_qc_pass") == true


func _check_failure_paths(directory: String) -> bool:
	var path := directory.path_join("checks.json")
	var campaign := Campaign.open_slot(path, "ordinary")
	if campaign.start().outcome != "started":
		return _fail("Cannot set up independent checks")
	if campaign.deliver(Campaign.CONTRACT_ID, {"fixture_qc_pass": true}).outcome != "qc_failed":
		return _fail("Self-reported approval worked without a trusted product validator")
	if Campaign.open_slot(path, "calm") != null:
		return _fail("An ordinary slot opened as calm")

	# Make the rename fail after the temporary file was written.
	if DirAccess.remove_absolute(path) != OK or DirAccess.make_dir_absolute(path) != OK:
		return _fail("Cannot stage a failed replacement")
	var blocked := Campaign.open_slot(path, "ordinary", _fixture_validator)
	if blocked == null or blocked.start().outcome != "save_failed" or blocked.inspect().story_coords != 0:
		return _fail("Failed replacement granted story state")
	if DirAccess.remove_absolute(path) != OK:
		return _fail("Cannot clear failed replacement")
	var active := Campaign.open_slot(path, "ordinary", _fixture_validator)
	if active == null or active.start().outcome != "started":
		return _fail("Cannot set up active-session regression")
	if DirAccess.remove_absolute(path) != OK or DirAccess.make_dir_absolute(path) != OK:
		return _fail("Cannot stage a failed settlement")
	if active.deliver(Campaign.CONTRACT_ID, {"fixture_qc_pass": true}).outcome != "save_failed" \
			or active.inspect().state != "active" or not active.inspect().unlocked.is_empty():
		return _fail("A failed settlement granted unlocks")
	if DirAccess.remove_absolute(path) != OK:
		return _fail("Cannot clear failed settlement")
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	if corrupt == null:
		return _fail("Cannot create corrupt-save regression")
	corrupt.store_string("{not json")
	corrupt.close()
	if Campaign.open_slot(path, "ordinary") != null:
		return _fail("Corrupt story save silently grants a fresh state")
	return true


func _fail(message: String) -> bool:
	printerr("Progression replay: " + message)
	quit(1)
	return false
