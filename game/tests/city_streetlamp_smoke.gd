extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(reason:String)->void:push_error(reason);quit(1)
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	for i in 4:await physics_frame
	var city:=current_scene
	var holder:=city.get_node("CityStreetlamps")
	if holder.get_child_count()!=32:fail("Missing streetlamps");return
	for label in ["CityLampPoles","CityLampArms","CityLampHeads"]:
		var batch:=city.get_node(label) as MultiMeshInstance3D
		if batch.multimesh.instance_count!=32:fail("Missing batched lamp art");return
	for pole in holder.get_children():
		var collider:=pole.get_child(0) as CollisionShape3D
		var p:=Layout.to_enu(pole.position)
		if not pole is StaticBody3D or not collider.shape is CylinderShape3D:
			fail("Missing independent lamp obstacle");return
		var e0:=500000.0+roundf((p[0]-500000.0)/120.0)*120.0
		var offset:=absf(p[0]-e0)
		if absf(offset-7.05)>.002 or collider.shape.radius>.091 or absf(collider.shape.height-5.2)>.0001 or absf(p[2]-102.31)>.002:
			fail("Lamp envelope or curb clearance mismatch");return
		var n:=p[1]-7400116.0
		if absf(wrapf(n+60,0,120)-60)<12:
			fail("Lamp blocks junction");return
		# 3.5 m sidewalk from offset 6.75 to 10.25; the pole
		# retains 3.11 m clear on the building-facing side.
		if 10.25-(offset+collider.shape.radius)<3.1:
			fail("Lamp obstructed the continuous walking strip");return
		var query:=PhysicsShapeQueryParameters3D.new()
		var probe:=SphereShape3D.new();probe.radius=.04
		query.shape=probe;query.transform=Transform3D(Basis.IDENTITY,pole.global_position)
		var hits:Array=city.get_world_3d().direct_space_state.intersect_shape(query,8)
		if not hits.any(func(hit):return hit.collider==pole):
			fail("Lamp collider absent");return
	print("GSA_OTA_CITY_STREETLAMP_PASS 32 3")
	var old:=city.get_instance_id();city=null;holder=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(old):fail("Streetlamps did not retire");return
	quit.call_deferred()
