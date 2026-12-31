extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(reason:String)->void:
	push_error(reason);quit(1)
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	var city:=current_scene
	var holder:=city.get_node("CityCurbsideParking")
	if holder.get_child_count()!=3 or city._curbside_count!=297:
		fail("Expected 297 curbside strips, in three render meshes: "+str(city._curbside_count));return
	var counts:Array[int]=[]
	for child in holder.get_children():
		if not child is MeshInstance3D or child.cast_shadow!=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			fail("Parking paint must be purely visual and batched");return
		var arrays:Array=child.mesh.surface_get_arrays(0)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var normals:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
		if vertices.size()%6!=0:fail("Parking rectangles must be planar triangles");return
		counts.append(vertices.size()/6)
		for i in range(0,vertices.size(),6):
			var valid_rectangle:=false
			for road in city._roads:
				var b:Array=road.bounds
				var east:bool=road.axis=="east"
				var center:float=(b[1]+b[3])*.5 if east else (b[0]+b[2])*.5
				if road.id=="east_e_0":center=500000.0
				var valid:=true
				var base:=500000.0 if east else 7400116.0
				var side:=0.0
				for j in range(i,i+6):
					var p:=Layout.to_enu(vertices[j])
					var cross:float=p[1] if east else p[0]
					var along:float=p[0] if east else p[1]
					var distance:=absf(cross-center)
					var intersection_distance:=absf(wrapf(along-base+60.0,0,120.0)-60.0)
					if side==0.0:side=signf(cross-center)
					if not Layout.in_bounds(p[0],p[1],[b[0]-.002,b[1]-.002,b[2]+.002,b[3]+.002]) or distance<3.19 or distance>6.752 or side!=signf(cross-center) or intersection_distance<11.998 or normals[j].distance_to(Vector3.UP)>.00002:
						valid=false;break
				if valid and child==holder.get_child(0):
					for j in range(i,i+6):
						var p:=Layout.to_enu(vertices[j])
						if absf((p[1] if east else p[0])-center)<4.348:valid=false;break
				if valid and child==holder.get_child(1):
					for j in range(i,i+6):
						var p:=Layout.to_enu(vertices[j])
						var distance:=absf((p[1] if east else p[0])-center)
						if distance<3.248 or distance>4.352:valid=false;break
				if valid:valid_rectangle=true;break
			if not valid_rectangle:fail("Parking rectangle escapes source envelope, through lane or junction clearance at "+str(vertices[i]));return
	if counts[0]!=297 or counts[1]!=297 or counts[2]<3000:
		fail("Incomplete parking pad/mark coverage");return
	print("GSA_OTA_CITY_CURBSIDE_PARKING_PASS ",city._curbside_count," ",counts)
	var retired:=city.get_instance_id()
	city=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(retired):fail("City scene did not retire");return
	quit.call_deferred()
