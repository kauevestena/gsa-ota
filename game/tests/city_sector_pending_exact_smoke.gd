extends SceneTree
const Layout=preload("res://city/sao_datum_layout.gd")
const Stream=preload("res://city/sector_stream.gd")

func prior(cells:Array[Vector2i],specs:Dictionary,active:Dictionary,e:float,n:float)->Variant:
	var nearest:Variant=null
	var distance:=INF
	for candidate in cells:
		if not specs.has(candidate) or active.has(candidate):continue
		var d:=Stream.sector_distance_squared(e,n,candidate)
		if d<distance:distance=d;nearest=candidate
	return nearest

func _initialize()->void:
	var specs:Dictionary={}
	for y in range(20):
		for x in range(-20,20):
			if (x*17+y*23)%7!=0:specs[Vector2i(x,y)]=true
	var active:Dictionary={}
	var pending:Array[Vector2i]=[]
	var wanted:Array[Vector2i]=[]
	var cells:=Vector2i(-9999,-9999)
	var checked:=0
	var loaded:=0
	var evicted:=0
	# Ordinary motion, diagonal transitions, stop, exact ties, reverse,
	# signed coordinates, and jumps crossing multiple canonical cells.
	for pass_index in 5:
		for i in 1000:
			var stride:=i if pass_index%2==0 else 999-i
			var e:=498100.0+stride*3.77
			var n:=7400200.0+float((stride*3+pass_index*317)%1800)
			if pass_index==4:e=500000.0;n=7400500.0
			var cell:=Layout.sector_at(e,n)
			if cell!=cells or i%30==0:
				cells=cell
				wanted=Stream.wanted(e,n,Layout.CITY)
				for old in active.keys():
					if Stream.sector_distance_squared(e,n,old)>Stream.UNLOAD_M*Stream.UNLOAD_M:
						active.erase(old);evicted+=1
				pending=Stream.missing(wanted,specs,active)
			var a:Variant=prior(wanted,specs,active,e,n)
			var b:Variant=Stream.take_nearest(pending,e,n)
			if a!=b:
				push_error("Nearest stream cell differed: "+str([pass_index,i,a,b]));quit(1);return
			if a!=null:active[a]=true;loaded+=1
			checked+=1
	if loaded<100 or evicted<100:
		push_error("Insufficient stream transitions");quit(1);return
	print("GSA_OTA_CITY_PENDING_EXACT_PASS ",checked," ",loaded," ",evicted)
	quit()
