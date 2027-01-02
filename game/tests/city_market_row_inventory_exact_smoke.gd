extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	change_scene_to_file("res://city/market_east_preview.tscn");await scene_changed
	var city:=current_scene
	var lots:Array=[]
	for cell in city._sector_specs:
		if cell.x>=0:continue
		for row in city._sector_specs[cell]:
			var p:=Layout.to_enu(row.position)
			lots.append({"name":row.name,"cell":[cell.x,cell.y],"bounds":[p[0]-row.width*.5,p[1]-row.depth*.5,p[0]+row.width*.5,p[1]+row.depth*.5],"height":row.height})
	var digest:=JSON.stringify({"lots":lots,"roads":city._market_roads}).sha256_text()
	if lots.size()!=613 or city._market_roads.size()!=8 or digest!="0faa15be93c535d03e621b81fb6eaeee2ede1ca55c598faf1aa125f257e80638":
		push_error("Market geometry inventory changed "+str([lots.size(),city._market_roads.size(),digest]));quit(1);return
	print("GSA_OTA_MARKET_GEOMETRY_EXACT_PASS ",lots.size()," ",city._market_roads.size()," ",digest)
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	quit.call_deferred()
