extends SceneTree
func _initialize():
	_run.call_deferred()
func _run():
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	RenderingServer.render_loop_enabled=false
	var records:=PackedStringArray()
	var meshes:=0
	var triangles:=0
	var buildings:=0
	var holders:Array=current_scene._sector_nodes.values()
	for holder in holders:
		for building in holder.get_children():
			buildings+=1
			for child in building.get_children():
				if not child is MeshInstance3D:continue
				meshes+=1
				var material:StandardMaterial3D=child.material_override
				var key:String=building.name+"|"+material.albedo_color.to_html()+"|"+str(child.cast_shadow)
				for surface in child.mesh.get_surface_count():
					var arr:Array=child.mesh.surface_get_arrays(surface)
					var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
					var n:PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
					var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
					var ids:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
					for i in range(0,ids.size(),3):
						var record:=key
						for c in 3:
							var j:=ids[i+c]
							# Exact triangle winding and quantized serialization;
							# all source coordinates generated from same boxes,
							# compare float components at submicrometre precision.
							record+="|%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f,%.7f"%[v[j].x,v[j].y,v[j].z,n[j].x,n[j].y,n[j].z,uv[j].x,uv[j].y]
						records.append(record);triangles+=1
	records.sort()
	var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256)
	for row in records:digest.update((row+"\n").to_utf8_buffer())
	# Source witness built from the same pre-batched 52 actual city
	# building shells, with 520 MeshInstances. Keep all triangles,
	# oriented attributes, and original colors/shadow policy.
	var witness:=digest.finish().hex_encode()
	if buildings!=52 or meshes!=364 or triangles!=203472 or witness!="ec09aed532acd044f62588cf02b1a64d75d901d1542df4b9e317c1ef8273989e":
		push_error("City frontage batching changed geometry or expected grouping "+str([buildings,meshes,triangles,witness]))
		quit(1);return
	print("GSA_OTA_CITY_FRONTAGE_BATCH_EXACT_PASS ",buildings," ",meshes," ",triangles," ",witness)
	quit()
