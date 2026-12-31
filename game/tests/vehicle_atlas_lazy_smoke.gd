extends SceneTree
## Compare every baked RGB8 mip chain with the exact lazy fallback.
const Glass = preload("res://street/street_traffic_glass.gd")

func _initialize() -> void:
	if ResourceLoader.has_cached(Glass.ATLAS_PAINTER_PATH):
		return _fail("Painter loaded before the bank was used")
	var baked := _atlas_images()
	if ResourceLoader.has_cached(Glass.ATLAS_PAINTER_PATH):
		return _fail("Stock atlas bank eagerly loaded the authoring script")
	# Model a missing or rejected bank in this isolated fresh process. No
	# packaged resource or user file is modified.
	Glass._bank_checked = true
	Glass._bank_data.clear()
	Glass._bank_slots = 0
	Glass._shared_atlas = null
	Glass._empty_cabin_atlas = null
	Glass._parked_panelvan_atlas = null
	Glass._front_cabin = null
	var fallback := _atlas_images()
	if not ResourceLoader.has_cached(Glass.ATLAS_PAINTER_PATH):
		return _fail("Missing bank did not activate the original fallback")
	for i in baked.size():
		if (baked[i].get_size() != fallback[i].get_size()
				or baked[i].get_format() != Image.FORMAT_RGB8
				or fallback[i].get_format() != Image.FORMAT_RGB8
				or not baked[i].has_mipmaps() or not fallback[i].has_mipmaps()
				or baked[i].get_data() != fallback[i].get_data()):
			return _fail("Atlas/mip bytes changed at slot %d" % i)
	print("GSA_OTA_VEHICLE_ATLAS_LAZY_PASS 4")
	quit()

func _atlas_images() -> Array[Image]:
	return [Glass.atlas().get_image(), Glass.empty_cabin_atlas().get_image(),
		Glass.parked_panelvan_atlas().get_image(), Glass.front_cabin().get_image()]

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
