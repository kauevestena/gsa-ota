extends SceneTree
const Art := preload("res://street/street_vehicle_art.gd")
const Glass := preload("res://street/street_traffic_glass.gd")


func _initialize() -> void:
	for style in [Art.Style.SEDAN, Art.Style.HATCHBACK, Art.Style.WAGON, Art.Style.DELIVERY]:
		Art._private_delivery_slider_track = false
		var stock := Art.new().make_car(style, Color("#8a9986"))
		Art._private_delivery_slider_track = true
		var candidate := Art.new().make_car(style, Color("#8a9986"))
		var a := stock.mesh.surface_get_arrays(0)
		var b := candidate.mesh.surface_get_arrays(0)
		if stock.mesh.get_aabb() != candidate.mesh.get_aabb() or candidate.mesh.get_surface_count() != 1:
			return _fail("The vehicle envelope or material batch changed")
		if style != Art.Style.DELIVERY:
			if a != b:
				return _fail("The guide changed an unrelated vehicle")
		else:
			var original := {}
			for row in range(0, a[Mesh.ARRAY_INDEX].size(), 3):
				var key := _triangle(a, row)
				original[key] = int(original.get(key, 0)) + 1
			var count := Vector2i.ZERO
			var footprints: Array[Array] = [[], []]
			for row in range(0, b[Mesh.ARRAY_INDEX].size(), 3):
				var key := _triangle(b, row)
				if int(original.get(key, 0)) > 0:
					original[key] -= 1
					continue
				var side := -1
				for corner: Array in key:
					var point: Vector3 = corner[0]
					var current := int(point.x > 0.0)
					var pigment: Color = corner[2]
					if (side != -1 and current != side) or point.y <= 0.722 or point.y >= 0.812 \
							or point.z <= 0.88 or point.z >= 1.75 or absf(point.x) <= 0.62 \
							or not corner[3].is_equal_approx(Glass.SOLID_UV) or corner[4] != Vector2.RIGHT \
							or pigment.a != 1.0 or pigment.to_html(false) not in ["79796b", "39403a", "595d50"]:
						print("GSA_PRIVATE_SLIDER_WITNESS ", key)
						return _fail("Track outside the upper stamped flange")
					side = current
					footprints[current].append(point)
				count[side] += 1
			if original.values().any(func(x: int) -> bool: return x != 0) or count != Vector2i(4, 4):
				return _fail("Old surfaces changed or not exactly four track faces per side")
			for side in 2:
				var box := AABB(footprints[side][0], Vector3.ZERO)
				for p: Vector3 in footprints[side]:
					box = box.expand(p)
				print("GSA_PRIVATE_SLIDER_BOUNDS ", JSON.stringify([side, str(box.position), str(box.end)]))
		stock.free()
		candidate.free()
	print("GSA_PRIVATE_DELIVERY_SLIDER_SCOPE_PASS 8")
	quit()


func _triangle(arrays: Array, i: int) -> Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var rows := []
	for j in 3:
		var row := faces[i + j]
		rows.append([points[row], arrays[Mesh.ARRAY_NORMAL][row], arrays[Mesh.ARRAY_COLOR][row],
			arrays[Mesh.ARRAY_TEX_UV][row], arrays[Mesh.ARRAY_TEX_UV2][row]])
	return rows


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
