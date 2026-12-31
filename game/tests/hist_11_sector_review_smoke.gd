extends SceneTree
## Use the shared, immutable prepared-evidence corpus. No live mission runs.
const Review := preload("res://science/hist_11_sector_review.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Pass the directory holding the pinned shared fixture.")
		return
	var inputs: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("inputs.json")))
	if not inputs is Dictionary or inputs.get("suite") != "hist-11-sector-delivery/0.1.0" \
			or inputs.get("sector_order") != Review.SECTORS or inputs.get("cases", []).size() != 7:
		_fail("Missing or invalid shared cases.")
		return
	var actual := {}
	for witness: Dictionary in inputs.cases:
		var result := Review.review(witness.protected_batches, witness.quality)
		actual[witness.id] = {"passed": result.passed, "uploaded_ids": result.uploaded_ids,
			"passed_ids": result.passed_ids}
	# The expected file is for verification only and loads after computation.
	var expected: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join("expected.json")))
	if not expected is Dictionary or expected.get("suite") != inputs.suite or actual != expected.get("reviews"):
		_fail("Shared sector acceptance outcomes differed.")
		return
	var old: String = Review.SECTORS[0]
	var batches: Array = [{"sector_id": old, "lidar_slice_count": 1}]
	var q: Dictionary = {"id": old, "cloud_pass": true, "pavement_pass": true}
	var ambiguous := Review.review(batches, [q, q.duplicate()])
	var empty := Review.review([{"sector_id": old, "lidar_slice_count": 0}], [q])
	var wrong_type := Review.review(batches, [{"id": old, "cloud_pass": 1, "pavement_pass": true}])
	if ambiguous.sectors[0].reason != "missing_review" or empty.sectors[0].reason != "missing_upload" \
			or wrong_type.sectors[0].reason != "missing_review":
		_fail("Malformed or ambiguous review inputs were accepted.")
		return
	print("GSA_OTA_HIST11_SECTOR_REVIEW_PASS 7")
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
