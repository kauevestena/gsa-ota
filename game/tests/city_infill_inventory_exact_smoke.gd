extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
const BASELINE="7c9e3c16a4e573f0517c8fbf66891eae29b38d2b7de51dfb01064abc7a70a52d"
const EXPECTED="32566851d9294cd1ecd53bfd39919966df2bb5b99b9eb17e0fea03fe8f78ea42"
# Exactly these 29 provisional lot bounds changed from the certified baseline.
const PRE_ALIGNMENT={
	"StreetInfill_0_1_2": [500017.0, 7400165.0, 500035.0, 7400183.0],
	"StreetInfill_0_2_2": [500018.5, 7400277.5, 500033.5, 7400294.5],
	"StreetInfill_0_3_0": [500018.0, 7400322.5, 500034.0, 7400337.5],
	"StreetInfill_0_3_1": [500064.5, 7400321.5, 500083.5, 7400338.5],
	"StreetInfill_0_4_0": [500017.0, 7400417.0, 500035.0, 7400435.0],
	"StreetInfill_0_5_0": [500018.5, 7400521.5, 500033.5, 7400538.5],
	"StreetInfill_0_6_0": [500017.5, 7400634.5, 500034.5, 7400649.5],
	"StreetInfill_0_6_2": [500017.0, 7400662.5, 500035.0, 7400677.5],
	"StreetInfill_0_7_2": [500018.5, 7400764.5, 500033.5, 7400783.5],
	"StreetInfill_0_8_2": [500017.5, 7400877.5, 500034.5, 7400894.5],
	"StreetInfill_0_9_0": [500017.0, 7400902.5, 500035.0, 7400917.5],
	"StreetInfill_1_3_0": [500133.5, 7400322.0, 500150.5, 7400338.0],
	"StreetInfill_1_3_1": [500166.5, 7400320.5, 500181.5, 7400339.5],
	"StreetInfill_5_0_3": [500564.5, 7400065.0, 500583.5, 7400083.0],
	"StreetInfill_5_1_3": [500566.0, 7400165.5, 500582.0, 7400182.5],
	"StreetInfill_5_2_3": [500565.0, 7400274.5, 500583.0, 7400289.5],
	"StreetInfill_5_3_1": [500565.925, 7400302.35, 500582.075, 7400317.65],
	"StreetInfill_5_6_1": [500566.5, 7400636.5, 500581.5, 7400655.5],
	"StreetInfill_5_7_3": [500565.0, 7400765.5, 500583.0, 7400782.5],
	"StreetInfill_5_8_3": [500566.5, 7400874.0, 500581.5, 7400890.0],
	"StreetInfill_6_0_2": [500617.5, 7400065.5, 500634.5, 7400082.5],
	"StreetInfill_6_1_2": [500616.5, 7400166.5, 500635.5, 7400181.5],
	"StreetInfill_6_2_2": [500618.0, 7400276.5, 500634.0, 7400295.5],
	"StreetInfill_6_3_0": [500618.775, 7400302.775, 500633.225, 7400317.225],
	"StreetInfill_6_6_0": [500617.0, 7400637.5, 500635.0, 7400654.5],
	"StreetInfill_6_6_2": [500616.5, 7400657.5, 500635.5, 7400674.5],
	"StreetInfill_6_7_2": [500618.0, 7400766.0, 500634.0, 7400782.0],
	"StreetInfill_6_8_2": [500617.0, 7400876.5, 500635.0, 7400895.5],
	"StreetInfill_6_9_0": [500617.925, 7400902.775, 500634.075, 7400917.225],
}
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
	var moved:=0
	for lot in result.city_vivid_preview:
		if not PRE_ALIGNMENT.has(lot.name):continue
		var old:Array=PRE_ALIGNMENT[lot.name]
		var move:=Vector2(lot.bounds[0]-old[0],lot.bounds[1]-old[1])
		if move.length()<4.5 or move.length()>8.01 or absf(move.x*move.y)>.001:
			push_error("Unexpected frontage displacement: "+lot.name);quit(1);return
		if absf(move.x-(lot.bounds[2]-old[2]))>.001 or absf(move.y-(lot.bounds[3]-old[3]))>.001:
			push_error("Frontage resized: "+lot.name);quit(1);return
		lot.bounds=old;moved+=1
	if moved!=29 or JSON.stringify(result).sha256_text()!=BASELINE:
		push_error("Unrelated lot inventory changed");quit(1);return
	print("GSA_OTA_CITY_INFILL_INVENTORY_EXACT_PASS 752 1306 ",digest)
	print("GSA_OTA_CITY_FRONTAGE_DELTA_PASS 29 ",BASELINE)
	quit.call_deferred()
