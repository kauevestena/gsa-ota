extends SceneTree
const Fixture = preload("res://campaign/hist_01_selected_privacy_reference.json")
const Review = preload("res://science/hist_01_selected_privacy_reference.gd")

func _initialize() -> void:
	var fixture: Dictionary = Fixture.data
	var before := var_to_bytes(fixture)
	var count := 0
	for scenario: Dictionary in fixture.cases:
		var source := Review.source_for(fixture, scenario)
		var frozen := var_to_bytes(source)
		for recipe: String in ["keep-all", "prune-rejected"]:
			var got := Review.review(source, recipe, fixture.source_format)
			var expected: Dictionary = scenario.expected[recipe].duplicate(true)
			for key: String in ["valid_photo_count", "reviewed_photo_count", "coverage_cells", "required_facade_count"]:
				expected[key] = int(expected[key])
			if JSON.stringify(got) != JSON.stringify(expected) or frozen != var_to_bytes(source):
				push_error("Selected privacy reference mismatch: " + scenario.id + " " + recipe)
				quit(1)
				return
			count += 1
	var bad: Array = fixture.protected.duplicate(true)
	bad[0].erase("masks")
	if not Review.review(bad, "prune-rejected", fixture.source_format).is_empty() or before != var_to_bytes(fixture):
		push_error("Missing mask metadata or modified fixture")
		quit(1)
		return
	bad = fixture.protected.duplicate(true)
	var dup: Dictionary = bad[0].duplicate(true)
	bad.append(dup)
	if Review.review(bad, "keep-all", fixture.source_format) != Review.review(fixture.protected, "keep-all", fixture.source_format):
		push_error("Duplicate selected IDs")
		quit(1)
		return
	dup.valid = false
	if not Review.review(bad, "keep-all", fixture.source_format).is_empty():
		push_error("Conflicting selected IDs")
		quit(1)
		return
	print("GSA_OTA_HIST01_SELECTED_PRIVACY_PASS ",count," 3")
	quit()
