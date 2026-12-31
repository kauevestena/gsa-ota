extends SceneTree

const Art = preload("res://street/street_vehicle_art.gd")

func _initialize() -> void:
	for style in [Art.Style.SEDAN, Art.Style.HATCHBACK, Art.Style.WAGON, Art.Style.DELIVERY]:
		for decorated in [false, true]:
			var arrays := Art.new()._surface_arrays(style, Color("#815c50"), decorated)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var marked := PackedByteArray()
			for i in verts.size():
				var v := verts[i]
				var lower := absf(v.y - 0.3342) < 0.0001 and absf(v.z - 1.6472) < 0.0001
				var upper := absf(v.y - 0.69679) < 0.0001 and absf(v.z - 1.3643) < 0.0001
				marked.append(int(normals[i].z > 0.75 and uv[i].x > 0.25 and uv[i].x < 0.5 and uv[i].y < 0.25 and (lower or upper)))
			var faces := 0
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			for i in range(0, indices.size(), 3):
				var subtotal := marked[indices[i]] + marked[indices[i+1]] + marked[indices[i+2]]
				if subtotal != 0 and subtotal != 3:
					push_error("Heater marker leaked into a partial triangle")
					quit(1)
					return
				faces += int(subtotal==3)
			if faces != (2 if style==Art.Style.HATCHBACK else 0):
				push_error("Found %d heater faces for %s/%s" % [faces, style, decorated])
				quit(1)
				return
	print("GSA_OTA_COMPACT_HEATER_SCOPE_PASS 2")
	quit()
