extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var result:Dictionary={}
	for name in ["market_east_preview","market_north_preview"]:
		change_scene_to_file("res://city/"+name+".tscn");await scene_changed
		var world:=current_scene
		var lots:Dictionary={}
		for cell in world._sector_specs:
			for row in world._sector_specs[cell]:
				lots[row.name]={"position":row.position,"dimensions":[row.width,row.height,row.depth],"cell":cell}
		result[name]=lots
		print("GSA_MARKET_NORTH_INVENTORY ",name," ",lots.size()," ",world._market_roads.size()," ",world._market_lots," ",world._market_frontage_lots)
		change_scene_to_file("res://Title.tscn");await scene_changed
		for i in 4:await process_frame
	var changed:=0
	for key in result.market_east_preview:
		if result.market_east_preview[key]!=result.market_north_preview.get(key):print("CHANGED ",key);changed+=1
	if result.market_east_preview.size()!=1919 or result.market_north_preview.size()!=2466 or changed!=0:
		push_error("Prior Market inventory changed");quit(1);return
	print("GSA_OTA_NORTH_MARKET_PREVIOUS_INVENTORY_PASS 1919 2466")
	quit.call_deferred()
