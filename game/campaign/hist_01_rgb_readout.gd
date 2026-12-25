extends RefCounted
## Literal decoded renderer RGB codes, not sensor radiometry or QC.
## The native evidence desk calls this only when a player requests it.

const Sensor := preload("res://campaign/hist_01_raw_image.gd")


static func measure(image: Image) -> Dictionary:
	if image == null or image.is_empty():
		return {}
	var count := image.get_width() * image.get_height()
	if count <= 0 or count > Sensor.IMAGE_SIZE.x * Sensor.IMAGE_SIZE.y or image.has_mipmaps():
		return {}
	var stride := 0
	match image.get_format():
		Image.FORMAT_RGB8:
			stride = 3
		Image.FORMAT_RGBA8:
			stride = 4
		_:
			return {}
	var raw := image.get_data()
	if raw.size() != count * stride:
		return {}
	# On little-endian x86-64, one signed word contains four RGBA bytes.
	# For RGB8, expand a detached snapshot only when the repeat probe
	# predicts a benefit or both extrema are literally witnessed.
	# The original image and byte counts are never changed.
	var parallel := count >= 65_536 and OS.get_processor_count() >= 2 \
		and Thread.is_main_thread() and not OS.has_feature("web")
	var middle := count >> 1 if parallel else count
	var use_left := stride == 4 and OS.has_feature("x86_64")
	var use_right := use_left
	if stride == 3 and OS.has_feature("x86_64"):
		use_left = _rgb_repeat_probe(raw, 0, middle)
		use_right = parallel and _rgb_repeat_probe(raw, middle, count)
	# Both literal extrema must be witnessed in the complete RGB image.
	# An unsuccessful bounded probe uses the unchanged reduction.
	var saturated := stride == 3 and not use_left and not use_right and count >= 65_536 \
		and _has_triplet(raw, 0) and _has_triplet(raw, 255)
	var words := PackedInt32Array()
	if use_left or use_right or (saturated and OS.has_feature("x86_64")):
		if stride == 4:
			words = raw.to_int32_array()
		else:
			var opaque := image.duplicate()
			opaque.convert(Image.FORMAT_RGBA8)
			words = opaque.get_data().to_int32_array()
		if words.size() != count:
			use_left = false
			use_right = false

	# The workers read immutable snapshots and write their own result slots.
	if not parallel:
		if saturated:
			return _scan_saturated_words(words, 0, count) if words.size() == count else _scan_saturated(raw, 0, count)
		return _scan_words(words, 0, count) if use_left else _scan(raw, stride, 0, count)
	var pieces: Array[Dictionary] = [{}, {}]
	var task := func(index: int) -> void:
		if index == 0:
			if saturated:
				pieces[0] = _scan_saturated_words(words, 0, middle) if words.size() == count else _scan_saturated(raw, 0, middle)
			else:
				pieces[0] = _scan_words(words, 0, middle) if use_left else _scan(raw, stride, 0, middle)
		elif saturated:
			pieces[1] = _scan_saturated_words(words, middle, count) if words.size() == count else _scan_saturated(raw, middle, count)
		else:
			pieces[1] = _scan_words(words, middle, count) if use_right else _scan(raw, stride, middle, count)
	var group := WorkerThreadPool.add_group_task(task, 2, 2)
	WorkerThreadPool.wait_for_group_task_completion(group)
	var merged := {}
	for part in pieces:
		if part.is_empty():
			return {}
		if merged.is_empty():
			merged = part
			continue
		for channel in 3:
			merged.minimum_rgb8[channel] = mini(merged.minimum_rgb8[channel], part.minimum_rgb8[channel])
			merged.maximum_rgb8[channel] = maxi(merged.maximum_rgb8[channel], part.maximum_rgb8[channel])
		for key in ["pixels", "all_channels_zero", "all_channels_255", "any_channel_255"]:
			merged[key] += part[key]
	merged.uniform_codes = merged.minimum_rgb8 == merged.maximum_rgb8
	return merged


# Same two 511-step samples as _scan_words, using literal RGB bytes.
# This only chooses a scan path; every pixel still contributes exactly.
static func _rgb_repeat_probe(raw: PackedByteArray, first: int, last: int) -> bool:
	if last-first < 4096:
		return false
	var repeated := 0
	var midpoint := first + ((last-first) >> 1)
	for start in [first, midpoint]:
		for at in range((start+1)*3, (start+512)*3, 3):
			if raw[at] == raw[at-3] and raw[at + 1] == raw[at-2] and raw[at + 2] == raw[at-1]:
				repeated += 1
	return repeated >= 350


static func _scan(raw: PackedByteArray, stride: int, first: int, last: int) -> Dictionary:
	if stride == 3:
		return _scan_rgb(raw, first, last)
	var start := first * stride
	var lower := Vector3i(raw[start], raw[start + 1], raw[start + 2])
	var upper := lower
	var black := 0
	var white := 0
	var any_255 := 0
	for offset in range(start, last * stride, stride):
		if stride == 4 and raw[offset + 3] != 255:
			return {}
		var red := raw[offset]
		var green := raw[offset + 1]
		var blue := raw[offset + 2]
		# Integer vector operations reduce all three channels together.
		# These are literal byte codes; no Color conversion is involved.
		var sample := Vector3i(red, green, blue)
		lower = lower.min(sample)
		upper = upper.max(sample)
		if red == 255 or green == 255 or blue == 255:
			any_255 += 1
			if (red & green & blue) == 255:
				white += 1
		elif (red | green | blue) == 0:
			black += 1

	return {
		"pixels": last - first, "minimum_rgb8": [lower.x, lower.y, lower.z],
		"maximum_rgb8": [upper.x, upper.y, upper.z],
		"all_channels_zero": black, "all_channels_255": white, "any_channel_255": any_255,
		"uniform_codes": lower == upper,
	}


# RGB has no alpha channel; do not repeat the format test per pixel.
static func _scan_rgb(raw: PackedByteArray, first: int, last: int) -> Dictionary:
	var start := first * 3
	var lower := Vector3i(raw[start], raw[start + 1], raw[start + 2])
	var upper := lower
	var black := 0
	var white := 0
	var any_255 := 0
	for offset in range(start, last * 3, 3):
		var red := raw[offset]
		var green := raw[offset + 1]
		var blue := raw[offset + 2]
		# Integer vector operations reduce all three channels together.
		# These are literal byte codes; no Color conversion is involved.
		var sample := Vector3i(red, green, blue)
		lower = lower.min(sample)
		upper = upper.max(sample)
		if red == 255 or green == 255 or blue == 255:
			any_255 += 1
			if (red & green & blue) == 255:
				white += 1
		elif (red | green | blue) == 0:
			black += 1

	return {
		"pixels": last - first, "minimum_rgb8": [lower.x, lower.y, lower.z],
		"maximum_rgb8": [upper.x, upper.y, upper.z],
		"all_channels_zero": black, "all_channels_255": white, "any_channel_255": any_255,
		"uniform_codes": lower == upper,
	}

static func _scan_words_full(words: PackedInt32Array, first: int, last: int) -> Dictionary:
	var lower := Vector3i(255, 255, 255)
	var upper := Vector3i.ZERO
	var black := 0
	var white := 0
	var any_255 := 0
	for i in range(first, last):
		var word := words[i]
		# A signed int32 with alpha 255 has an arithmetic high byte of -1.
		# Reject partial transparency before interpreting the three color bytes.
		if (word >> 24) != -1:
			return {}
		var red := word & 255
		var green := (word >> 8) & 255
		var blue := (word >> 16) & 255
		var sample := Vector3i(red, green, blue)
		lower = lower.min(sample)
		upper = upper.max(sample)
		if word == -1:
			white += 1
			any_255 += 1
		# Complement the three color bytes: 255 becomes zero. The
		# subtraction/borrow test detects whether any of these bytes is
		# zero; the mask explicitly excludes the verified alpha byte.
		elif ((~word - 0x00010101) & word & 0x00808080) != 0:
			any_255 += 1
		elif word == -16777216:
			black += 1
	return {
		"pixels": last - first, "minimum_rgb8": [lower.x, lower.y, lower.z],
		"maximum_rgb8": [upper.x, upper.y, upper.z],
		"all_channels_zero": black, "all_channels_255": white, "any_channel_255": any_255,
		"uniform_codes": lower == upper,
	}

# Renderer images commonly contain repeated adjacent RGB codes. Probe only
# to choose a scan strategy; both paths inspect every distinct value exactly.
# A previously processed opaque, nonsaturated, nonblack word has already
# contributed its extrema and has no count contribution, so matching that
# exact word is safe to skip even when a special pixel occurred between them.
static func _scan_words(words: PackedInt32Array, first: int, last: int) -> Dictionary:
	if last-first < 4096:
		return _scan_words_full(words,first,last)
	var repeated:=0
	for j in range(first+1,first+512):
		if words[j]==words[j-1]:
			repeated+=1
	var midpoint: int=first+((last-first)>>1)
	for j in range(midpoint+1,midpoint+512):
		if words[j]==words[j-1]:
			repeated+=1
	if repeated<350:
		return _scan_words_full(words,first,last)
	var lower:=Vector3i(255,255,255)
	var upper:=Vector3i.ZERO
	var black:=0
	var white:=0
	var any_255:=0
	var previous_ordinary := 0x100000000 # Outside the signed 32-bit word domain.
	for i in range(first,last):
		var word:=words[i]
		if word==previous_ordinary:
			continue
		if (word>>24)!=-1:
			return {}
		var sample:=Vector3i(word&255,(word>>8)&255,(word>>16)&255)
		lower=lower.min(sample)
		upper=upper.max(sample)
		if word==-1:
			white+=1
			any_255+=1
		elif ((~word-0x00010101)&word&0x00808080)!=0:
			any_255+=1
		elif word==-16777216:
			black+=1
		else:
			previous_ordinary=word
	return {"pixels":last-first,"minimum_rgb8":[lower.x,lower.y,lower.z],
		"maximum_rgb8":[upper.x,upper.y,upper.z],"all_channels_zero":black,
		"all_channels_255":white,"any_channel_255":any_255,"uniform_codes":lower==upper}

# A literal all-zero and all-255 aligned triplet proves the global
# extrema. Bounded probing never infers an unobserved code.
static func _has_triplet(raw: PackedByteArray, code: int) -> bool:
	var at := -1
	for attempt in 128:
		at = raw.find(code, at + 1)
		if at < 0 or at >= mini(raw.size() - 2, 49_152):
			return false
		if at % 3 == 0 and raw[at + 1] == code and raw[at + 2] == code:
			return true
	return false

static func _scan_saturated(raw: PackedByteArray, first: int, last: int) -> Dictionary:
	var black := 0
	var white := 0
	var any_255 := 0
	for offset in range(first * 3, last * 3, 3):
		var red := raw[offset]
		var green := raw[offset + 1]
		var blue := raw[offset + 2]
		if red == 255 or green == 255 or blue == 255:
			any_255 += 1
			if (red & green & blue) == 255:
				white += 1
		elif (red | green | blue) == 0:
			black += 1
	# Called only when the complete image contains both observed triplets;
	# each worker returns the proven global extrema, not local extrema.
	return {
		"pixels": last - first, "minimum_rgb8": [0, 0, 0], "maximum_rgb8": [255, 255, 255],
		"all_channels_zero": black, "all_channels_255": white, "any_channel_255": any_255,
		"uniform_codes": false,
	}


# For the witnessed RGB-only path, detached opaque RGBA words have
# the same three literal codes. The conversion cannot change alpha
# or the source image. Count codes without repeated byte loads.
static func _scan_saturated_words(words: PackedInt32Array, first: int, last: int) -> Dictionary:
	# Each worker counts only its own bounded subrange. Native packed-word
	# counts handle literal black and white. A single borrow-mask pass then
	# counts every pixel containing at least one 255 channel, including white.
	var part := words.slice(first, last)
	var black := part.count(-16777216)
	var white := part.count(-1)
	var any_255 := 0
	for word in part:
		if ((~word - 0x00010101) & word & 0x00808080) != 0:
			any_255 += 1
	return {
		"pixels": last - first, "minimum_rgb8": [0, 0, 0], "maximum_rgb8": [255, 255, 255],
		"all_channels_zero": black, "all_channels_255": white, "any_channel_255": any_255,
		"uniform_codes": false,
	}
