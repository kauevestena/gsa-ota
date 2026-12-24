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
	# On little-endian x86-64, one signed word contains the four RGBA bytes.
	# Keep the original byte-wise path on every other target, including RGB8.
	var words := raw.to_int32_array() if stride == 4 and OS.has_feature("x86_64") else PackedInt32Array()

	# Split only large native reviews, from the main thread. The workers
	# read the same immutable byte snapshot and write only their own
	# preallocated result slots. Never access the live image off-thread.
	if count < 65_536 or OS.get_processor_count() < 2 or not Thread.is_main_thread() or OS.has_feature("web"):
		return _scan_words(words, 0, count) if not words.is_empty() else _scan(raw, stride, 0, count)
	var middle := count >> 1
	var pieces: Array[Dictionary] = [{}, {}]
	var task := func(index: int) -> void:
		if index == 0:
			pieces[0] = _scan_words(words, 0, middle) if not words.is_empty() else _scan(raw, stride, 0, middle)
		else:
			pieces[1] = _scan_words(words, middle, count) if not words.is_empty() else _scan(raw, stride, middle, count)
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
