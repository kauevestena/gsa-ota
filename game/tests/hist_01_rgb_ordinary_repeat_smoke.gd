extends SceneTree
const Readout = preload("res://campaign/hist_01_rgb_readout.gd")

func _initialize() -> void:
	_run.call_deferred()

# Independent scalar reference; no packed word shortcut or repeat skipping.
func _reference(image: Image) -> Dictionary:
	var stride := 4 if image.get_format()==Image.FORMAT_RGBA8 else 3
	var raw := image.get_data()
	var lo := [255,255,255]
	var hi := [0,0,0]
	var black := 0
	var white := 0
	var saturated := 0
	for i in range(0,raw.size(),stride):
		if stride==4 and raw[i+3]!=255:
			return {}
		var all_zero:=true
		var all_full:=true
		var any_full:=false
		for c in 3:
			var v:=int(raw[i+c])
			lo[c]=mini(lo[c],v)
			hi[c]=maxi(hi[c],v)
			all_zero=all_zero and v==0
			all_full=all_full and v==255
			any_full=any_full or v==255
		black+=int(all_zero)
		white+=int(all_full)
		saturated+=int(any_full)
	return {"pixels":image.get_width()*image.get_height(),"minimum_rgb8":lo,"maximum_rgb8":hi,
		"all_channels_zero":black,"all_channels_255":white,"any_channel_255":saturated,"uniform_codes":lo==hi}

func _run() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=725481
	var checked:=0
	# Odd halves, threshold edges, distinct channel min/max, repeated ordinary
	# words separated by black/white/one saturated channel, and a random control.
	for dims: Vector2i in [Vector2i(1,1),Vector2i(63,65),Vector2i(64,64),Vector2i(257,257),Vector2i(640,360)]:
		for format in [Image.FORMAT_RGB8,Image.FORMAT_RGBA8]:
			var stride:=4 if format==Image.FORMAT_RGBA8 else 3
			for pattern in 5:
				var n: int=dims.x*dims.y
				var pixels:=PackedByteArray()
				pixels.resize(n*stride)
				var prior:=[14,80,97]
				for i in n:
					var row: Array
					match pattern:
						0: row=[14,80,97]
						1: row=[[31,52,73],[31,52,73],[0,0,0],[31,52,73],[255,255,255],[31,52,73],[255,10,0],[3,7,193]][i%8]
						2:
							if i%6==0:
								prior=[rng.randi_range(0,255),rng.randi_range(0,255),rng.randi_range(0,255)]
							row=prior
						3: row=[rng.randi_range(0,255),rng.randi_range(0,255),rng.randi_range(0,255)]
						4: row=[31,52,73] if i<n/2 else [rng.randi_range(0,255),rng.randi_range(0,255),rng.randi_range(0,255)]
					for c in 3:pixels[i*stride+c]=row[c]
					if stride==4:pixels[i*stride+3]=255
				var image:=Image.create_from_data(dims.x,dims.y,false,format,pixels)
				if format == Image.FORMAT_RGB8 and n >= 4096:
					# The dispatch probe never stands in for the exact reduction.
					if pattern == 0:
						assert(Readout._rgb_repeat_probe(pixels,0,n))
					elif pattern == 3:
						assert(not Readout._rgb_repeat_probe(pixels,0,n))
				var expected:=_reference(image)
				assert(Readout.measure(image)==expected, "RGB witness mismatch")
				assert(image.get_data()==pixels, "Changed input image")
				checked+=1
				if stride==4 and pattern in [0,1,2,4]:
					# Transparent word at the start, middle and last position,
					# including outside both adaptive probe ranges.
					var positions: Array=[0,int(n/3),int(n/2),n-1]
					for index in positions:
						var invalid:=pixels.duplicate()
						invalid[index*4+3]=254
						var broken:=Image.create_from_data(dims.x,dims.y,false,format,invalid)
						assert(_reference(broken).is_empty() and Readout.measure(broken).is_empty(), "Accepted nonopaque word")
						checked+=1
	print("GSA_OTA_HIST01_RGB_ORDINARY_REPEAT_PASS ",checked)
	_extrema_cases()
	_saturated_word_cases()
	_saturated_partition_cases()
	quit()


func _extrema_cases() -> void:
	var dims := Vector2i(257, 257)
	var count := dims.x * dims.y  # An odd number of pixels crosses the worker boundary.
	var pixels := PackedByteArray()
	pixels.resize(count * 3)
	for i in count:
		for c in 3:
			pixels[3*i+c] = 1 + (i * (7+2*c) + c*19) % 254
	# Aligned witnesses in the first half; the other half has neither.
	for pattern in 5:
		var data := pixels.duplicate()
		match pattern:
			0:
				for c in 3:
					data[3*37+c] = 0
					data[3*41+c] = 255
					data[3*33027+c] = 255
			1:
				# Unaligned triplets cross a pixel boundary, no black/white pixel.
				for c in 3:
					data[3*37+1+c] = 0
					data[3*41+2+c] = 255
			2:
				# Real extremes beyond the bounded first probe; fall back exactly.
				for c in 3:
					data[3*20000+c] = 0
					data[3*20001+c] = 255
			3:
				for c in 3:
					data[3*37+c] = 0
				# One saturated channel alone is not a white triplet.
				data[3*41] = 255
			4:
				for c in 3:
					data[3*41+c] = 255
				data[3*37] = 0
		assert(Readout._has_triplet(data,0) == (pattern in [0,3]))
		assert(Readout._has_triplet(data,255) == (pattern in [0,4]))
		assert(not Readout._rgb_repeat_probe(data,0,count/2))
		assert(not Readout._rgb_repeat_probe(data,count/2,count))
		var image := Image.create_from_data(dims.x,dims.y,false,Image.FORMAT_RGB8,data)
		var expected := _reference(image)
		assert(Readout.measure(image) == expected)
		assert(image.get_data() == data)
	print("GSA_OTA_HIST01_RGB_WITNESSED_EXTREMA_PASS 5")


func _saturated_word_cases() -> void:
	# Full pairs of byte codes with 0/1/127/128/254/255 in the
	# third channel. Rotate channel positions to challenge borrow masks.
	var dims := Vector2i(256, 257)
	var n := dims.x * dims.y
	for rotation in 3:
		var bytes := PackedByteArray()
		bytes.resize(n * 3)
		for i in n:
			var codes := [i & 255, (i >> 8) & 255, [0,1,127,128,254,255][i % 6]]
			for c in 3:
				bytes[i*3+c] = codes[(c+rotation)%3]
		for c in 3:
			bytes[c] = 0
			bytes[3+c] = 255
		var src := Image.create_from_data(dims.x,dims.y,false,Image.FORMAT_RGB8,bytes)
		assert(Readout._has_triplet(bytes,0) and Readout._has_triplet(bytes,255))
		assert(not Readout._rgb_repeat_probe(bytes,0,n/2) and not Readout._rgb_repeat_probe(bytes,n/2,n))
		assert(Readout.measure(src)==_reference(src) and src.get_data()==bytes)
	print("GSA_OTA_HIST01_RGB_SATURATED_WORD_PASS 3")


func _saturated_partition_cases() -> void:
	# Literal opaque RGB triples include black/white outside the selected
	# partition, partial saturation inside it, and extrema sentinels at
	# both sides. Slicing must not count the adjacent worker's pixels.
	var raw := PackedByteArray([255,255,255, 0,0,0, 255,0,7, 3,255,1,
		0,0,0, 8,2,255, 255,255,255, 0,0,0, 255,255,255])
	var image := Image.create_from_data(9,1,false,Image.FORMAT_RGB8,raw)
	var opaque: Image = image.duplicate()
	opaque.convert(Image.FORMAT_RGBA8)
	var words := PackedInt32Array()
	for i in 9:
		words.append(-16777216 | raw[3*i] | (raw[3*i+1] << 8) | (raw[3*i+2] << 16))
	if OS.has_feature("x86_64"):
		assert(opaque.get_data().to_int32_array()==words)
	var original_words := words.duplicate()
	for row in [[0,9,3,3,6],[1,6,2,0,3],[2,4,0,0,2],
			[4,5,1,0,0],[6,8,1,1,1],[8,9,0,1,1]]:
		var result := Readout._scan_saturated_words(words,row[0],row[1])
		assert(result.pixels==row[1]-row[0] and result.all_channels_zero==row[2]
			and result.all_channels_255==row[3] and result.any_channel_255==row[4])
		assert(result==Readout._scan_saturated(raw,row[0],row[1]))
	assert(image.get_data()==raw and original_words==words)
	print("GSA_OTA_HIST01_RGB_SATURATED_PARTITION_PASS 6")
