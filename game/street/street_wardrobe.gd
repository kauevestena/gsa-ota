extends RefCounted
## Small original diffuse patterns. The horizontal axis wraps around the body:
## back is x=24, front x=72. Details are cloth colour, not decal meshes.

const LOOKS := ["work jacket", "crossbody commuter", "dock worker", "track jacket", "quilted vest"]
# Keep stock Street loading on the exact baked textures. Only the
# editor generators, alternate palettes, or a missing bank need the painter.
const PAINTER_PATH := "res://street/street_wardrobe_painter.gd"
static var _painter: Script

static func _procedural_painter() -> Script:
	if _painter == null:
		_painter = load(PAINTER_PATH)
	return _painter


# In texture pixels, ordered bottom-to-top, with the first at seam center.
const QUILT_BAFFLES := [72.0, 58.0, 44.0, 30.0, 17.0]
# Field vest pocket outlines in the same wrapped 96 px atlas used by
# the skinned torso. Front pockets sit at x=64/80, notebook at x=24.
# The last edge lands on the existing 1.160 m chest ring.
const FIELD_POCKET_ROWS := [35.0, 44.0]
const FIELD_POCKETS := [Vector4(64, 6, 35, 52.156197), Vector4(80, 7, 35, 52.156197), Vector4(24, 10, 35, 52.156197)]


const TROUSER_LOOKS := ["worn denim", "pressed slacks", "dock canvas", "track stripes", "chino seams"]
static var _trouser_patterns: Dictionary = {}
# Each entry is one immutable 96×96 diffuse texture, including mipmaps.
# A fixed limit also bounds retention during alternate palette auditions.
const TORSO_CACHE_LIMIT := 8
static var _torso_patterns: Array[Dictionary] = []
const TORSO_BANK_PATH := "res://street/torso_atlases.zst"
const TORSO_BANK_RAW_SIZE := 221480
const TORSO_BANK_PACKED_SIZE := 69777
const TORSO_BANK_SHA256 := "6e9ec336f938d4c15d5d780d6234e4c3a40ecaf37231af8a6d494c83a8a6b2c5"
const TORSO_ATLAS_BYTES := 36858 # 96×96 RGB8 and all six smaller mip levels.
static var _torso_bank_checked := false
static var _torso_bank: Dictionary = {}


# The seam wraps at x=0/64; x=16 is the back of each leg and x=48 the
# front. Each thigh mirrors its UVs so the same map fits both sides.
static func trouser_texture(base: Color, look: int, surveyor: bool,
		short_skin := Color.TRANSPARENT) -> ImageTexture:
	var key := "%s:%d:%s" % [base.to_html(false), look, surveyor]
	var shorts := not surveyor and look == 3 and short_skin.a > 0.0
	if shorts:
		key += ":shorts:" + short_skin.to_html(false)
	if _trouser_patterns.has(key):
		return _trouser_patterns[key]
	var img := _take_walkwear(["trousers", base, look, surveyor, short_skin])
	if img == null:
		img = _paint_trousers(base, look, surveyor, short_skin)
	var cloth := ImageTexture.create_from_image(img)
	# The playable cast is fixed. Bound the cache for diagnostic alternate palettes.
	if _trouser_patterns.size() >= 24:
		_trouser_patterns.clear()
	_trouser_patterns[key] = cloth
	return cloth


static func _paint_trousers(base: Color, look: int, surveyor: bool, short_skin: Color) -> Image:
	return _procedural_painter()._paint_trousers(base, look, surveyor, short_skin)


# Cut the stripe cleanly at the warm-weather nylon hem and keep the
# calves and ribbed socks on the existing 64×80 leg atlas and sole rig.
# Same immutable authored swatches on repeated Street entry. Materials
# themselves remain per actor; exact Color keys do not quantize palette tests.
const SLEEVE_CACHE_LIMIT := 4
static var _track_sleeves: Dictionary[Color, ImageTexture] = {}
static var _dock_sleeves: Dictionary[Color, ImageTexture] = {}
static var _coat_sleeves: Dictionary[Color, ImageTexture] = {}
static var _field_sleeves: Dictionary[Color, ImageTexture] = {}
static var _quilt_sleeves: Dictionary[Color, ImageTexture] = {}


static func _remember_sleeve(cache: Dictionary[Color, ImageTexture],
		base: Color, image: Image) -> ImageTexture:
	var texture := ImageTexture.create_from_image(image)
	if cache.size() >= SLEEVE_CACHE_LIMIT:
		cache.erase(cache.keys()[0])
	cache[base] = texture
	return texture


static func track_sleeve_texture(base: Color) -> ImageTexture:
	if _track_sleeves.has(base):
		return _track_sleeves[base]
	var img := _take_walkwear(["track", base])
	if img == null:
		img = _paint_track_sleeve(base)
	return _remember_sleeve(_track_sleeves, base, img)


static func _paint_track_sleeve(base: Color) -> Image:
	return _procedural_painter()._paint_track_sleeve(base)


static func dock_sleeve_texture(base: Color) -> ImageTexture:
	if _dock_sleeves.has(base):
		return _dock_sleeves[base]
	var img := _take_walkwear(["dock", base])
	if img == null:
		img = _paint_dock_sleeve(base)
	return _remember_sleeve(_dock_sleeves, base, img)


static func _paint_dock_sleeve(base: Color) -> Image:
	return _procedural_painter()._paint_dock_sleeve(base)


static func coat_sleeve_texture(base: Color) -> ImageTexture:
	if _coat_sleeves.has(base):
		return _coat_sleeves[base]
	var img := _take_walkwear(["coat", base])
	if img == null:
		img = _paint_coat_sleeve(base)
	return _remember_sleeve(_coat_sleeves, base, img)


static func field_sleeve_texture(base: Color) -> ImageTexture:
	if _field_sleeves.has(base):
		return _field_sleeves[base]
	var img := _take_walkwear(["field", base])
	if img == null:
		img = _paint_field_sleeve(base)
	return _remember_sleeve(_field_sleeves, base, img)


static func _paint_field_sleeve(base: Color) -> Image:
	return _procedural_painter()._paint_field_sleeve(base)


static func quilt_sleeve_texture(base: Color) -> ImageTexture:
	if _quilt_sleeves.has(base):
		return _quilt_sleeves[base]
	var img := _take_walkwear(["quilt", base])
	if img == null:
		img = _paint_quilt_sleeve(base)
	return _remember_sleeve(_quilt_sleeves, base, img)


static func _paint_quilt_sleeve(base: Color) -> Image:
	return _procedural_painter()._paint_quilt_sleeve(base)


static func _paint_coat_sleeve(base: Color) -> Image:
	return _procedural_painter()._paint_coat_sleeve(base)


static func _dock_yoke_tone(base: Color) -> Color:
	return base.lerp(Color("#647c85"), 0.85)


static func cloth_tone(color: Color, look: int, surveyor: bool) -> Color:
	if surveyor:
		return Color("#646851")
	if look == 2:
		return color.lerp(Color("#906a4d"), 0.52)
	if look == 3:
		return color.lerp(Color("#204846"), 0.65)
	if look == 4:
		# Slate knit distinguishes the rolled sleeves from bare skin while
		# keeping the tobacco canvas and sand trousers visually separate.
		return color.lerp(Color("#667780"), 0.79)
	return color


static func texture(base: Color, look: int, surveyor: bool) -> ImageTexture:
	# Use the full color, not quantized HTML, so fractional palettes do
	# not collide. The walker and seated driver can share the same vest.
	for painted in _torso_patterns:
		if painted.base == base and painted.look == look and painted.surveyor == surveyor:
			return painted.texture
	var img := _read_torso_template(base, look, surveyor)
	if img == null:
		img = _paint_torso(base, look, surveyor)
	var painted := ImageTexture.create_from_image(img)
	if _torso_patterns.size() >= TORSO_CACHE_LIMIT:
		_torso_patterns.pop_front()
	_torso_patterns.append({"base": base, "look": look, "surveyor": surveyor, "texture": painted})
	return painted


const WALKWEAR_PATH := "res://street/walkwear_swatches.zst"
const WALKWEAR_LAYOUT := {"trousers": Vector3i(64, 80, 20475), "dock": Vector3i(48, 48, 9210), "track": Vector3i(64, 96, 24573), "coat": Vector3i(48, 48, 9210), "field": Vector3i(48, 48, 9210), "quilt": Vector3i(48, 48, 9210)}
const WALKWEAR_RAW_SIZE := 185068
const WALKWEAR_PACKED_SIZE := 37297
const WALKWEAR_SHA256 := "8713b1f3eab4a6b464af97fd22399fe3e461b004928564542a07bd7c7a855424"
static var _walkwear_checked := false
static var _walkwear: Dictionary = {}


static func _read_walkwear(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() != WALKWEAR_PACKED_SIZE:
		return {}
	var packed := f.get_buffer(WALKWEAR_PACKED_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != WALKWEAR_SHA256:
		return {}
	var raw := packed.decompress(WALKWEAR_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != WALKWEAR_RAW_SIZE:
		return {}
	var data: Variant = bytes_to_var(raw) # Data only.
	if not (data is Dictionary and data.size() == LOOKS.size() + 6):
		return {}
	var styles := {"trousers": 0, "dock": 0, "track": 0, "coat": 0, "field": 0, "quilt": 0}
	for key in data:
		if not (key is Array and key.size() >= 2 and key[0] is String and WALKWEAR_LAYOUT.has(key[0])
				and key[1] is Color and data[key] is PackedByteArray):
			return {}
		if key[0] == "trousers":
			if not (key.size() == 5 and key[2] is int and key[2] >= 0 and key[2] < LOOKS.size()
					and key[3] is bool and key[4] is Color):
				return {}
		elif key.size() != 2:
			return {}
		var spec: Vector3i = WALKWEAR_LAYOUT[key[0]]
		if data[key].size() != spec.z:
			return {}
		styles[key[0]] += 1
	if styles != {"trousers": LOOKS.size() + 1, "dock": 1, "track": 1, "coat": 1, "field": 1, "quilt": 1}:
		return {}
	return data


static func _take_walkwear(key: Array) -> Image:
	if not _walkwear_checked:
		_walkwear_checked = true
		_walkwear = _read_walkwear(WALKWEAR_PATH)
	if not _walkwear.has(key):
		return null
	var spec: Vector3i = WALKWEAR_LAYOUT[key[0]]
	var pixels: PackedByteArray = _walkwear[key]
	_walkwear.erase(key)
	return Image.create_from_data(spec.x, spec.y, true, Image.FORMAT_RGB8, pixels)


static func _read_torso_bank(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() != TORSO_BANK_PACKED_SIZE:
		return {}
	var packed := file.get_buffer(TORSO_BANK_PACKED_SIZE)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(packed)
	if digest.finish().hex_encode() != TORSO_BANK_SHA256:
		return {}
	var raw := packed.decompress(TORSO_BANK_RAW_SIZE, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != TORSO_BANK_RAW_SIZE:
		return {}
	var data: Variant = bytes_to_var(raw) # Data only.
	if not (data is Dictionary and data.size() == LOOKS.size() + 1):
		return {}
	for key in data:
		if not (key is Array and key.size() == 3 and key[0] is Color and key[1] is int and key[2] is bool
				and key[1] >= 0 and key[1] < LOOKS.size() and (not key[2] or key[1] == 0)):
			return {}
		if not (data[key] is PackedByteArray and data[key].size() == TORSO_ATLAS_BYTES):
			return {}
	return data


static func _read_torso_template(base: Color, look: int, surveyor: bool) -> Image:
	if not _torso_bank_checked:
		_torso_bank_checked = true
		_torso_bank = _read_torso_bank(TORSO_BANK_PATH)
	var key := [base, look, surveyor]
	if not _torso_bank.has(key):
		return null
	var pixels: PackedByteArray = _torso_bank[key]
	# The normal bounded texture cache owns the result after first use.
	_torso_bank.erase(key)
	return Image.create_from_data(96, 96, true, Image.FORMAT_RGB8, pixels)


static func _paint_torso(base: Color, look: int, surveyor: bool) -> Image:
	return _procedural_painter()._paint_torso(base, look, surveyor)


# The original art diagnostic compares generated grain with the baked atlas.
static func _torso_grain_image(base: Color) -> Image:
	return _procedural_painter()._torso_grain_image(base)

