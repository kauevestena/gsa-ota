extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
const Stream=preload("res://city/sector_stream.gd")
func _initialize():
	var cases:=0
	for e in [497999.0,498000.0,498380.0,499999.0,500000.0,500120.0,500500.0,501999.0,502000.0]:
		for n in [7399999.0,7400000.0,7400380.0,7400500.0,7400999.0,7401000.0,7401999.0,7402000.0]:
			for radius in [0.0,380.0,430.0]:
				var expected:Array[Vector2i]=[]
				for y in range(20):
					for x in range(-20,20):
						var xe:=500000.0+x*100.0
						var yn:=7400000.0+y*100.0
						var dx:=maxf(0.0,maxf(xe-e,e-xe-100.0))
						var dy:=maxf(0.0,maxf(yn-n,n-yn-100.0))
						if dx*dx+dy*dy<=radius*radius:expected.append(Vector2i(x,y))
				if Stream.wanted(e,n,Layout.CITY,radius)!=expected:
					push_error("Source signed sector radius mismatch "+str([e,n,radius]));quit(1);return
				cases+=1
	print("GSA_OTA_CITY_SECTOR_EXACT_PASS ",cases)
	quit()
