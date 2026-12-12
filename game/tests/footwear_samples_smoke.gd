extends SceneTree
## Fingerprint the original shoe surfaces from the pinned engine, including
## alternate sole heights and repeated warm instances after cache eviction.
const F = preload("res://street/street_footwear.gd")
const ORIGINAL := "8adc077e64906b7342a1e19bd7b906d6c22465454224224ce21ab64b01f57e54"

func _initialize() -> void:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	var samples := 0
	for pass_id in 3:
		for style in F.LABELS.size():
			for side: float in [-1.0, 1.0]:
				var height := 0.068 if pass_id != 1 else 0.068 + float(style + 1) * 0.000037
				var first := F.mesh(style, side, height)
				var next := F.mesh(style, side, height)
				if first == next or first.get_surface_count() != 1 or first.surface_get_arrays(0) != next.surface_get_arrays(0):
					push_error("Footwear no longer owns its complete mesh")
					quit(1)
					return
				h.update(var_to_bytes([style, side, height, first.get_aabb(), first.surface_get_format(0), first.surface_get_arrays(0)]))
				samples += 1
	var fingerprint := h.finish().hex_encode()
	if not F._sample_bank_checked or F._sample_bank.size() != F.CUTS.size() * 2:
		push_error("The bundled footwear bank did not load")
		quit(1)
		return
	for slot: Array in F._sample_bank:
		if not slot.is_empty():
			push_error("A canonical footwear style/side missed its bank sample")
			quit(1)
			return
	if samples != 36 or fingerprint != ORIGINAL or F._samples.size() != F.SAMPLE_LIMIT:
		push_error("The bounded footwear samples changed the exact stock build or eviction")
		quit(1)
		return
	print("GSA_OTA_FOOTWEAR_SURFACES_EXACT_PASS 36")
	quit()
