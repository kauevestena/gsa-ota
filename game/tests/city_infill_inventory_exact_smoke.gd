extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
const EXPECTED="7c9e3c16a4e573f0517c8fbf66891eae29b38d2b7de51dfb01064abc7a70a52d"
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var result:Dictionary={}
	for name in ["connected_east_preview","city_vivid_preview"]:
		change_scene_to_file("res://city/"+name+".tscn");await scene_changed
		var world:=current_scene
		var lots:Array=[]
		for cell in world._sector_specs:
			for row in world._sector_specs[cell]:
				var enu:=Layout.to_enu(row.position)
				lots.append({"name":row.name,"bounds":[enu[0]-row.width*.5,enu[1]-row.depth*.5,enu[0]+row.width*.5,enu[1]+row.depth*.5],"height":row.height,"cell":[cell.x,cell.y]})
		result[name]=lots
		change_scene_to_file("res://Title.tscn");await scene_changed
		for i in 4:await process_frame
	var digest:=JSON.stringify(result).sha256_text()
	if result.connected_east_preview.size()!=752 or result.city_vivid_preview.size()!=1306 or digest!=EXPECTED:
		push_error("Exact quiet/vivid lot plan changed: "+digest);quit(1);return
	print("GSA_OTA_CITY_INFILL_INVENTORY_EXACT_PASS 752 1306 ",digest)
	quit.call_deferred()
