extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var prior:Dictionary={}
	for name in ["market_full_preview","freight_approach_preview"]:
		change_scene_to_file("res://city/"+name+".tscn");await scene_changed
		var world:=current_scene
		var lots:Dictionary={}
		var new_count:=0;var new_cells:=0
		for cell in world._sector_specs:
			if cell.x<0 and cell.y>=10:new_cells+=1
			for row in world._sector_specs[cell]:
				if lots.has(row.name):push_error("Duplicate lot ID "+row.name);quit(1);return
				lots[row.name]={"position":row.position,"dimensions":[row.width,row.height,row.depth],"cell":cell,"color":row.get("color"),"yaw":row.get("yaw")}
				if cell.x>=0 or cell.y<10:continue
				new_count+=1
				if cell.x< -20 or cell.y<10 or cell.y>=15:push_error("New lot outside Market");quit(1);return
				var p:=Layout.to_enu(row.position)
				var b:Array=[p[0]-row.width*.5,p[1]-row.depth*.5,p[0]+row.width*.5,p[1]+row.depth*.5]
				if world._roads.any(func(road):return Layout.overlaps(b,road.bounds,3.97)):
					push_error("New lot overlaps road "+row.name);quit(1);return
		if name=="market_full_preview":
			prior=lots
			if lots.size()!=3644:push_error("Previous inventory count");quit(1);return
		else:
			for id in prior:
				if prior[id]!=lots.get(id):
					push_error("Earlier lot changed "+id+" "+str([prior[id],lots.get(id)]));quit(1);return
			var expected:Array=[]
			for road in Layout.clipped_roads([498000.0,7399976.0,500000.0,7401500.0]):
				if String(road.id).begins_with("west_"):expected.append(road)
			if world._market_roads!=expected or new_cells!=100 or new_count<900 or lots.size()!=3644+new_count:
				push_error("Full Market inventory "+str([new_count,new_cells,lots.size(),world._market_roads.size()]));quit(1);return
			print("GSA_OTA_FREIGHT_APPROACH_INVENTORY_PASS ",prior.size()," ",lots.size()," ",new_count," ",new_cells," ",expected.size())
		change_scene_to_file("res://Title.tscn");await scene_changed
		for i in 4:await process_frame
	quit.call_deferred()
