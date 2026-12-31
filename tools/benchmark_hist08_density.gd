extends SceneTree
## Run against the pinned Godot executable with --headless --path game
## --script tools/benchmark_hist08_density.gd (or an exported --main-pack).
## This only measures a detached HIST-08 Office calculation, not FPS.
const D = preload("res://science/hist08_rain_office_density.gd")
const C = preload("res://science/hist08_cumulative_office.gd")


func _initialize() -> void:
	var cloud := C.prepared(["west", "middle", "east"])
	var rows := cloud.filter(func(row): return D.Avenue.office_contains(row.position_enu_m))
	var out := {}
	for mode in ["density", "panel_candidates", "cumulative", "cumulative_filtered"]:
		var timings: Array[int] = []
		var witness := HashingContext.new()
		witness.start(HashingContext.HASH_SHA256)
		for i in 16:
			var start := Time.get_ticks_usec()
			var report: Dictionary
			match mode:
				"density": report = D.review(rows)
				"panel_candidates": report = D._review_cropped_panel_candidates_validated(rows)
				"cumulative": report = C.review(cloud, 3, false)
				"cumulative_filtered": report = C.review(cloud, 3, true)
			var elapsed := Time.get_ticks_usec() - start
			if report.is_empty():
				push_error("Density benchmark returned an empty report")
				quit(1)
				return
			witness.update(var_to_bytes(report))
			if i >= 4:
				timings.append(elapsed)
		timings.sort()
		out[mode] = {
			"median_us": (timings[5] + timings[6]) / 2.0,
			"p95_us": timings[11],
			"digest": witness.finish().hex_encode(),
		}
	print("DENSITY_ROUND_BENCH ", JSON.stringify(out))
	quit()
