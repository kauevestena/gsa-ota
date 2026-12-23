extends SceneTree
const Practice := preload("res://science/drainage_two_pass_practice.gd")
const Layout = preload("res://campaign/hist02_practice_layout.json")
const Passes = preload("res://campaign/hist02_practice_passes.json")


func _initialize() -> void:
	var rehearsal := Practice.new()
	if not rehearsal.configure(Layout.data, Passes.data) or rehearsal.configure(Layout.data, Passes.data):
		return _fail("Invalid one-time setup")
	var ids := rehearsal.target_ids()
	if ids.size() != 12 or rehearsal.capture("wrong", 0) or rehearsal.capture(ids[0], -1) or rehearsal.capture(ids[0], 2):
		return _fail("Incorrect target/station handling")
	if rehearsal.snapshot().reviewed or rehearsal.offload() != 0:
		return _fail("Empty rehearsal is not yet reviewed")
	for id in ids:
		if not rehearsal.capture(id, 0) or not rehearsal.capture(id, 0):
			return _fail("First pass capture failed")
	var state := rehearsal.snapshot()
	if state.photographed != 12 or state.pending != 24 or state.protected != 0 or not rehearsal.review().points.is_empty():
		return _fail("Pending evidence or repeated same-station images invented positions")
	if rehearsal.offload() != 24 or rehearsal.snapshot().review_current:
		return _fail("Offload did not mark review stale")
	if not rehearsal.review().points.is_empty():
		return _fail("Repeated first pass does not provide intersection")
	for id in ids:
		if not rehearsal.capture(id, 1):
			return _fail("Opposite pass capture failed")
	if not rehearsal.review().points.is_empty() or rehearsal.offload() != 12:
		return _fail("Unprotected opposite views were allowed into the Office")
	if rehearsal.snapshot().review_current:
		return _fail("Review still marked current after new offload")
	var reviewed := rehearsal.review()
	var snapshot := rehearsal.snapshot()
	if reviewed.points.size() != 12 or not snapshot.review_current or snapshot.resolved_at_review != 12 or snapshot.pending != 0 or snapshot.protected != 36:
		return _fail("Protected two pass did not resolve all drains")
	for target: Dictionary in Layout.data.targets:
		var point: Array = reviewed.points[target.id].enu_m
		for axis in 3:
			if absf(point[axis] - target.position_enu_m[axis] - Practice.BIAS[axis]) > 1e-7:
				return _fail("Bias disappeared from reconstructed result")
		if snapshot.rows[target.id].protected != [2, 1]:
			return _fail("Per-station custody count differs")
	reviewed.points.clear()
	if rehearsal.snapshot().resolved_at_review != 12:
		return _fail("Returned result modified review")
	rehearsal.reset()
	if rehearsal.snapshot().pending != 0 or rehearsal.snapshot().protected != 0 or rehearsal.snapshot().reviewed:
		return _fail("Reset did not clear only practice state")
	for i in Practice.MAX_PHOTOS:
		if not rehearsal.capture(ids[0], 0):
			return _fail("Unexpected practice capacity")
	if rehearsal.capture(ids[0], 0) or rehearsal.snapshot().remaining_capacity != 0:
		return _fail("Practice buffer not bounded")
	print("GSA_OTA_HIST02_TWO_PASS_PRACTICE_PASS 12 36")
	rehearsal.reset()
	for i in 3:
		if not rehearsal.capture(ids[0],0):
			return _fail("Missing clear review sample")
	if not rehearsal.capture(ids[0],0,false) or rehearsal.offload()!=4 or not rehearsal.capture(ids[0],1):
		return _fail("Prepared rejected/offload sample missing")
	var all:=rehearsal.review()
	var pruned:=rehearsal.review("prune-rejected")
	var again:=rehearsal.review()
	if all.selection.fraction!=0.75 or all.selection.fraction_passed or pruned.selection.fraction!=1.0 or not pruned.selection.fraction_passed \
			or all.selection!=again.selection or all.selection.selected_ids.size()!=4 or pruned.selection.selected_ids.size()!=3:
		return _fail("Explicit recipe selection did not preserve default")
	if not pruned.points.is_empty() or rehearsal.snapshot().protected!=4 or rehearsal.snapshot().pending!=1:
		return _fail("Pending opposite view or pruning created geometry")
	pruned.selection.selected_ids.clear()
	if rehearsal.review("prune-rejected").selection.selected_ids.size()!=3:
		return _fail("Returned selection mutated evidence")
	rehearsal.reset()
	if not rehearsal.capture(ids[0],0,false) or rehearsal.offload()!=1:
		return _fail("Missing all-rejected case")
	var no_valid:=rehearsal.review("prune-rejected")
	if no_valid.selection.selected_ids.size()!=1 or no_valid.selection.fraction!=0.0 or no_valid.selection.fraction_passed:
		return _fail("All-rejected set was treated as valid")
	rehearsal.reset()
	if rehearsal.review("prune-rejected").selection.fraction!=null:
		return _fail("Unprotected empty review fabricated fraction")
	print("GSA_OTA_HIST02_PRACTICE_RECIPE_PASS 3 4")

	quit(0)


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
