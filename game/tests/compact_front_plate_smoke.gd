extends SceneTree
const Art = preload("res://street/street_vehicle_art.gd")
func _initialize() -> void:
	for style in [Art.Style.HATCHBACK, Art.Style.SEDAN, Art.Style.WAGON, Art.Style.DELIVERY]:
		for styled in [false, true]:
			var mesh: Array = Art.new()._surface_arrays(style, Color("#815c50"), styled)
			var pos: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
			var nor: PackedVector3Array = mesh[Mesh.ARRAY_NORMAL]
			var faces: PackedInt32Array = mesh[Mesh.ARRAY_INDEX]
			var count := 0
			for i in range(0, faces.size(), 3):
				var hits := 0
				for j in 3:
					var k := faces[i+j]
					var p := pos[k]
					if nor[k].z < -0.999 and absf(absf(p.x)-0.576)<0.0001 and absf(p.z+1.888)<0.0001 and 							(absf(p.y+0.129)<0.0001 or absf(p.y+0.075)<0.0001):
						hits += 1
				if hits != 3 and hits != 0:
					push_error("A neighboring face would inherit an interpolated plate tag")
					quit(1)
					return
				count += int(hits == 3)
			if count != (2 if style == Art.Style.HATCHBACK else 0):
				push_error("Wrong bumper plate scope")
				quit(1)
				return
	print("GSA_OTA_COMPACT_FRONT_PLATE_SCOPE_PASS 2")
	quit()
