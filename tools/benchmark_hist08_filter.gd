extends SceneTree
## Run with the pinned Godot executable and an exported --main-pack, or
## --path game. The same detached prepared cloud is evaluated each time.
## This is an Office calculation benchmark, not a gameplay frame-rate test.
const C = preload("res://science/hist08_cumulative_office.gd")
const F = preload("res://science/hist08_rain_filter.gd")

func _initialize() -> void:
	var cloud := C.prepared(["west", "middle", "east"])
	var report := {}
	for filtered in [false, true]:
		var times: Array[int] = []
		var witness := HashingContext.new()
		witness.start(HashingContext.HASH_SHA256)
		for i in 16:
			var start := Time.get_ticks_usec()
			var output := F._review_validated_original(cloud, filtered)
			var elapsed := Time.get_ticks_usec() - start
			if output.is_empty():
				push_error("Office filter returned no report")
				quit(1)
				return
			witness.update(var_to_bytes(output))
			if i >= 4:
				times.append(elapsed)
		times.sort()
		report[str(filtered)] = {
			"median_us": (times[5] + times[6]) / 2.0,
			"p95_us": times[11],
			"digest": witness.finish().hex_encode(),
		}
	print("GSA_HIST08_FILTER_BENCH ", JSON.stringify({"points": cloud.size(), "warmup": 4, "measured": 12, "rows": report}))
	quit()
