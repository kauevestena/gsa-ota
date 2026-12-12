extends SceneTree
## Verify complete RGB8 mip chains against the original Image operations,
## including the bounded shared byte cache and alternate source format.

const Street = preload("res://street/street.gd")
const STRENGTHS := [0.37, 0.22, 0.39, 0.26, 0.32, 0.23, 0.29, 0.20, 0.31, 0.36, 0.24, 0.18, 0.10, 0.19, 0.15]

func _initialize() -> void:
	var first := Street.new()
	var second := Street.new()
	var packed := FileAccess.get_file_as_bytes(Street.GRAIN_BANK_PATH)
	var stem := "user://grain-bank-verification-%d" % OS.get_process_id()
	if packed.size() != Street.GRAIN_BANK_PACKED_SIZE or not Street._read_grain_preset(stem).is_empty():
		_fail(first, second, "Missing bank or stock file could not be distinguished")
		return
	var corrupted := packed.duplicate()
	corrupted[corrupted.size() / 2] ^= 1
	var temporary := FileAccess.open(stem, FileAccess.WRITE)
	if temporary == null:
		_fail(first, second, "Could not prepare isolated corrupt-bank fixture")
		return
	temporary.store_buffer(corrupted)
	temporary.close()
	var invalid := Street._read_grain_preset(stem)
	DirAccess.remove_absolute(stem)
	if not invalid.is_empty():
		_fail(first, second, "Corrupt street-grain bank was accepted")
		return
	var n := FastNoiseLite.new()
	n.seed = 149
	n.frequency = 0.25
	var raw := n.get_seamless_image(Street.GRAIN_SIZE, Street.GRAIN_SIZE)
	var readings := 0
	for k: float in STRENGTHS:
		var want := _reference(raw, k)
		var a := first._grain_image(k)
		var b := second._grain_image(k)
		if readings == 0 and first._grain_preset.size() != Street.GRAIN_BANK_RAW_SIZE:
			_fail(first, second, "The stock branch fell back instead of loading the baked bytes")
			return
		if not _exact(a, want) or not _exact(b, want) or a == b:
			_fail(first, second, "Grain mip chain, ownership or cache changed")
			return
		readings += 2
	for i in 19:
		var q := 0.411 + 0.004 * i
		if not _exact(first._grain_image(q), _reference(raw, q)):
			_fail(first, second, "Unlisted strength differs")
			return
		readings += 1
	if Street._grain_mip_bytes.size() != Street.GRAIN_CACHE_LIMIT:
		_fail(first, second, "Cache bound changed")
		return
	if not _exact(second._grain_image(STRENGTHS[0]), _reference(raw, STRENGTHS[0])):
		_fail(first, second, "Evicted original material changed")
		return
	readings += 1
	# The original method remains available for non-L8 inputs.
	var converted: Image = raw.duplicate()
	converted.convert(Image.FORMAT_RGB8)
	second._raw_grain = converted
	if not _exact(second._grain_image(0.602), _reference(converted, 0.602)):
		_fail(first, second, "Non-luminance fallback changed")
		return
	readings += 1
	first.free()
	second.free()
	print("GSA_OTA_STREET_MATERIAL_GRAIN_EXACT_PASS ", readings)
	quit()

func _exact(a: Image, b: Image) -> bool:
	return a.get_format() == b.get_format() and a.get_size() == b.get_size() and a.get_mipmap_count() == b.get_mipmap_count() and a.get_data() == b.get_data()

func _reference(raw: Image, strength: float) -> Image:
	var im := Image.create_empty(Street.GRAIN_SIZE, Street.GRAIN_SIZE, false, Image.FORMAT_RGB8)
	for y in Street.GRAIN_SIZE:
		for x in Street.GRAIN_SIZE:
			var v := lerpf(1.0-strength, 1.0, raw.get_pixel(x,y).r)
			im.set_pixel(x,y,Color(v,v,v))
	im.generate_mipmaps()
	return im

func _fail(a: Node, b: Node, message: String) -> void:
	a.free()
	b.free()
	push_error(message)
	quit(1)
