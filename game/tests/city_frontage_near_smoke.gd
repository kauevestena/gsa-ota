extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
func _initialize()->void:_run.call_deferred()
func fail(reason:String)->void:push_error(reason);quit(1)
func _run()->void:
	change_scene_to_file("res://city/old_center_preview.tscn");await scene_changed
	var city:=current_scene
	var count:=0
	var moved:=0
	var boxes:Array=[]
	for cell in city._sector_specs:
		for site in city._sector_specs[cell]:
			var a:PackedStringArray=site.name.split("_")
			if a.size()!=5:fail("Unexpected source name");return
			var col:=int(a[1]);var row:=int(a[2]);var face:=int(a[3]);var bay:=int(a[4])
			var e0:=500000.0+col*120.0
			var n0:=7400116.0+row*120.0
			var old_e:=e0+28.0+bay*32.0
			var old_n:=n0+31.0+face*58.0
			var p:=Layout.to_enu(site.position)
			var w:float=site.width;var d:float=site.depth
			var box:=[p[0]-w*.5,p[1]-d*.5,p[0]+w*.5,p[1]+d*.5]
			if cell!=Layout.sector_at(old_e,old_n) or not city._available_provisional_lot(box,[500281.0,7400358.0,500419.0,7400450.0]):
				fail("Closer frontage changed reserved evidence or sector identity");return
			for other in boxes:
				if Layout.overlaps(box,other):fail("Provisional lot overlap");return
			boxes.append(box)
			if absf(p[0]-old_e)>.001 or absf(p[1]-old_n)>.001:
				moved+=1
				var expected_n:=n0+23.75 if face==0 else n0+96.25
				if absf(p[1]-expected_n)>.001 or Layout.overlaps(box,[500890.0,7400122.75,500910.0,7400134.0],.5):
					fail("Frontage gap or arrival access invalid");return
			count+=1
	if count!=303 or moved!=city._closer_frontage_count or moved<200:
		fail("Not enough closer provisional blocks: "+str([count,moved,city._closer_frontage_count]));return
	print("GSA_OTA_CITY_CLOSER_FRONTAGE_PASS ",count," ",moved)
	var retired:=city.get_instance_id()
	city=null
	change_scene_to_file("res://Title.tscn");await scene_changed
	for i in 4:await process_frame
	if is_instance_id_valid(retired):fail("City scene did not retire");return
	quit.call_deferred()
