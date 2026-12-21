extends SceneTree

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	var a:=bytes_to_var(FileAccess.get_file_as_bytes(args[0]).decompress(103956,FileAccess.COMPRESSION_ZSTD)) as Array
	var b:=bytes_to_var(FileAccess.get_file_as_bytes(args[1]).decompress(102196,FileAccess.COMPRESSION_ZSTD)) as Array
	if a.size()!=5 or b.size()!=5 or a[0]!=b[0] or a[1]!=b[1] or a[3]!=b[3] or a[4]!=b[4]:
		push_error("Changed unrelated headwear"); quit(1); return
	var changes:=0
	for cap in 2:
		var old: Array=a[2][cap][1]
		var new: Array=b[2][cap][1]
		var ia: PackedInt32Array=old[Mesh.ARRAY_INDEX]
		var ib: PackedInt32Array=new[Mesh.ARRAY_INDEX]
		if a[2][cap][0]!=b[2][cap][0] or ia.size()!=ib.size():
			push_error("Changed cap topology"); quit(1); return
		for i in ia.size():
			var va: Vector3=old[Mesh.ARRAY_VERTEX][ia[i]]
			var vb: Vector3=new[Mesh.ARRAY_VERTEX][ib[i]]
			if va!=vb or old[Mesh.ARRAY_COLOR][ia[i]]!=new[Mesh.ARRAY_COLOR][ib[i]]:
				push_error("Changed cap position or pigment"); quit(1); return
			if old[Mesh.ARRAY_NORMAL][ia[i]]!=new[Mesh.ARRAY_NORMAL][ib[i]]:
				if a[2][cap][0]!=&"field" or vb.z>0.003 or vb.y<0.119 or vb.y>0.156:
					push_error("Changed a normal outside the field-cap visor"); quit(1); return
				changes+=1
	if changes!=72:
		push_error("Unexpected count of changed visor normals " + str(changes)); quit(1); return
	print("GSA_OTA_PRIVATE_FIELD_CAP_VISOR_NORMALS_PASS ",changes)
	quit()
