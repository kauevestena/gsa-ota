extends SceneTree
const Human=preload("res://street/street_human.gd")
const Face=preload("res://street/street_face.gd")

func _initialize()->void:
	_run.call_deferred()

func _pair(h:Node3D,bands:Dictionary[int,PackedVector3Array])->Array:
	return [h._glasses_arm_samples(-1.0,bands),h._glasses_arm_samples(1.0,bands)]

func _run()->void:
	var human:=Human.new()
	var samples:Array[PackedVector3Array]=[]
	for i in Human.HEADS.size():
		var profile:Vector4=Human.HEADS[i]
		var face:=Face.mesh(profile.z,profile.w,i,Color("#a67f61"))
		var stock:=face.get_faces()
		for shift in [-0.07,-0.008,0.0,0.0005,0.02]:
			var custom:=stock.duplicate()
			if shift!=0.0:
				for k in custom.size():custom[k].y+=shift
			samples.append(custom)
	var tested:=0
	for triangles in samples:
		var old:=Face.horizontal_bands(triangles)
		var subset:=human._temple_bands(triangles)
		for row in [10,11]:
			if old.get(row,PackedVector3Array())!=subset.get(row,PackedVector3Array()):
				return _fail("Temple band did not preserve its exact triangle order")
		for row in subset:
			if row not in [10,11]:return _fail("Unneeded temple band")
		if var_to_bytes(_pair(human,old))!=var_to_bytes(_pair(human,subset)):
			return _fail("Fitted glasses geometry differs")
		tested+=1
	print("GSA_OTA_TEMPLE_BANDS_EXACT_PASS ",tested)
	if "--bench" in OS.get_cmdline_user_args():
		var triangles:=samples[12]
		for mode in ["bands","pair"]:
			for repeat in 6:
				for trial in [false,true,true,false]:
					var t:=Time.get_ticks_usec()
					var count:=0
					for i in (300 if mode=="bands" else 120):
						var bands:=human._temple_bands(triangles) if trial else Face.horizontal_bands(triangles)
						if mode=="bands":
							count+=bands.get(10,PackedVector3Array()).size()+bands.get(11,PackedVector3Array()).size()
						else:
							var arms:=_pair(human,bands)
							count+=arms[0][Mesh.ARRAY_INDEX].size()+arms[1][Mesh.ARRAY_INDEX].size()
					print("TEMPLE_BENCH ",mode," ","new" if trial else "old"," ",Time.get_ticks_usec()-t," ",count)
	human._body.free()
	human._leg_rig.free()
	human.free()
	for i in 3:await process_frame
	print("GSA_OTA_TEMPLE_BANDS_NORMAL_EXIT_PASS")
	quit.call_deferred()

func _fail(s:String)->void:
	push_error(s)
	quit(1)
