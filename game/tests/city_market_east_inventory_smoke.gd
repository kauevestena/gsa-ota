extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var result:Dictionary={}
	for name in ["city_vivid_preview","market_east_preview"]:
		change_scene_to_file("res://city/"+name+".tscn");await scene_changed
		var world:=current_scene
		var lots:Array=[]
		for cell in world._sector_specs:
			if cell.x<0:continue
			for row in world._sector_specs[cell]:
				var enu:=Layout.to_enu(row.position)
				lots.append({"name":row.name,"bounds":[enu[0]-row.width*.5,enu[1]-row.depth*.5,enu[0]+row.width*.5,enu[1]+row.depth*.5],"height":row.height,"cell":[cell.x,cell.y]})
		result[name]=lots
		change_scene_to_file("res://Title.tscn");await scene_changed
		for i in 4:await process_frame
	if result.city_vivid_preview.size()!=1306 or result.city_vivid_preview!=result.market_east_preview:
		push_error("Market changed existing eastern lots");quit(1);return
	print("GSA_OTA_MARKET_EAST_INVENTORY_EXACT_PASS 1306")
	quit.call_deferred()
