extends SceneTree
## Fingerprint the authored shoe surfaces from the pinned engine, including
## alternate sole heights and repeated warm instances after cache eviction.
const F = preload("res://street/street_footwear.gd")
const EXPECTED := "ec8ab313f5c34c375bc83d6d200f06eb23bf1a5a3d5cc04483eb0bcb60bc57a6"
# Measured on the original pre-art commit. Only field-boot colors are excluded.
# For the runner panel change, reconstruct precisely its prior colors in the
# protected fingerprint, keeping all geometry and the other resident colors.
const ORIGINAL_GEOMETRY_AND_RESIDENTS := "8f6d661e869f96759ef3749304933f10d8c7f35eac8401ae8dfb7d66b9d273b7"

func _initialize() -> void:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	var protected := HashingContext.new()
	protected.start(HashingContext.HASH_SHA256)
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
				var exact := first.surface_get_arrays(0)
				if style == 0:
					exact[Mesh.ARRAY_COLOR] = null
				elif style == 4:
					var prior := ArrayMesh.new()
					prior.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,F._build_arrays(style,side,height,false))
					var old := prior.surface_get_arrays(0)
					for field in Mesh.ARRAY_MAX:
						if field != Mesh.ARRAY_COLOR and exact[field] != old[field]:
							push_error("Runner panels changed protected geometry")
							quit(1)
							return
					exact[Mesh.ARRAY_COLOR] = old[Mesh.ARRAY_COLOR]
				protected.update(var_to_bytes([style, side, height, first.get_aabb(), first.surface_get_format(0), exact]))
				samples += 1
	var fingerprint := h.finish().hex_encode()
	if protected.finish().hex_encode() != ORIGINAL_GEOMETRY_AND_RESIDENTS:
		push_error("Field-boot finish must not change geometry or resident footwear")
		quit(1)
		return
	if not F._sample_bank_checked or F._sample_bank.size() != F.CUTS.size() * 2:
		push_error("The bundled footwear bank did not load")
		quit(1)
		return
	for slot: Array in F._sample_bank:
		if not slot.is_empty():
			push_error("A canonical footwear style/side missed its bank sample")
			quit(1)
			return
	if samples != 36 or fingerprint != EXPECTED or F._samples.size() != F.SAMPLE_LIMIT:
		push_error("The bounded footwear samples changed the exact authored build or eviction")
		quit(1)
		return
	print("GSA_OTA_FOOTWEAR_SURFACES_EXACT_PASS 36")
	quit()
