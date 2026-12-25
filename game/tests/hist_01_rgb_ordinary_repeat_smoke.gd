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
	quit()
