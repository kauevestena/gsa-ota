extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	change_scene_to_file("res://city/market_east_preview.tscn");await scene_changed
	var world:=current_scene
	var holder:=world.get_node_or_null("MarketStreetlamps")
	if holder==null:push_error("Missing Market lamps");quit(1);return
	var count:=holder.get_child_count()
	if count<30:push_error("Too few Market lamps "+str(count));quit(1);return
	for body in holder.get_children():
		var p:=Layout.to_enu(body.position)
		if Layout.sector_at(p[0],p[1])==Vector2i(-8,3):push_error("Market Hall reserve lamp");quit(1);return
		var bounds:Array=[p[0]-.09,p[1]-.09,p[0]+.09,p[1]+.09]
		if world._roads.any(func(r):return Layout.overlaps(bounds,r.bounds,.1)):
			push_error("Lamp pole road conflict "+str(p));quit(1);return
		var on_sidewalk:=false
		for road in world._market_roads:
			var b:Array=road.bounds
			if (road.axis=="east" and p[0]>b[0] and p[0]<b[2] and (absf(p[1]-b[1]-.0)<.4 or absf(p[1]-b[3])<.4)) or (road.axis=="north" and p[1]>b[1] and p[1]<b[3] and (absf(p[0]-b[0])<.4 or absf(p[0]-b[2])<.4)):
				on_sidewalk=true;break
		if not on_sidewalk:push_error("Lamp not on actual curb "+str(p));quit(1);return
		var col:=body.get_child(0) as CollisionShape3D
		if not col or not col.shape is CylinderShape3D or absf(col.shape.radius-.09)>.00001:
			push_error("Lamp collision shape mismatch");quit(1);return
	for name in ["MarketLampPoles","MarketLampArms","MarketLampHeads"]:
		var mesh:=world.get_node_or_null(name) as MultiMeshInstance3D
		if not mesh or mesh.multimesh.instance_count!=count:
			push_error("Market lamp visual batch mismatch");quit(1);return
	print("GSA_OTA_MARKET_LAMPS_PASS ",count)
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	quit.call_deferred()
