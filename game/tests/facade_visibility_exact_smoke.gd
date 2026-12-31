extends SceneTree
const C=preload("res://science/facade_capture.gd")
const CELL_OFFSETS=C.CELL_OFFSETS
const Camera=preload("res://science/camera_kernel.gd")

func _stock_cells(center: Array, origin: Array, velocity: Array) -> Array[int]:
	var corners := PackedInt32Array()
	corners.resize(9)
	corners.fill(-1)
	var cells: Array[int] = []
	for cell in 4:
		var east: float = center[0] + (cell % 2) - 0.5
		var up: float = center[2] + (0 if cell < 2 else 1) - 0.5
		# Preserve center-first and original corner order, including early rejection.
		if C._sample([east, center[1], up], origin, velocity).has("reason"):
			continue
		var visible := true
		for j in range(1, CELL_OFFSETS.size()):
			var index := (cell % 2) + (1 if j >= 3 else 0) + 3 * ((0 if cell < 2 else 1) + (1 if j % 2 == 0 else 0))
			if corners[index] < 0:
				var offset: Array = CELL_OFFSETS[j]
				corners[index] = int(C._sample([east + offset[0], center[1], up + offset[1]], origin, velocity).has("reason"))
			if corners[index] == 1:
				visible = false
				break
		if visible:
			cells.append(cell + 1)
	return cells


func _stock_capture(center: Array, origin: Array, velocity: Array) -> Dictionary:
	var sample:=C._sample(center,origin,velocity)
	if sample.has("reason"):
		return sample
	return {"id":"test","feature":"facade-a","center_enu_m":origin.duplicate(),
		"pixel":sample.pixel,"cells":_stock_cells(center,origin,velocity),"blur_px":sample.blur_px,
		"qualified":true,"calibration":C.CALIBRATION_ID,"orientation":C.PLATFORM,
		"time_s":12.0,"exposure_s":C.EXPOSURE_S,"pose_source":"ideal"}

func _initialize() -> void:
	var count:=0
	for forward in [0.0,-1.0,1e-155,1e-8,.25,1.5,3.0,12.0,1e154,1e308,INF,NAN]:
		for horizontal in [-1.00000001,-1.0,-.5,0.0,.5,.99999999,1.0,1.00000001]:
			for vertical in [-.75000001,-.75,-.4,0.0,.74999999,.75,.75000001]:
				for speed in [[0.0,0.0,0.0],[3.0,0.0,0.0],[0.0,4.0,0.0],[20.0,0.0,1.0],[INF,0.0,0.0]]:
					var point:= [horizontal*forward,forward,-vertical*forward]
					var stock:=not C._sample(point,[0.0,0.0,0.0],speed).has("reason")
					var actual:=C._visible_known_pinhole(point[0],-point[2],point[1],speed[0],-speed[2],speed[1])
					if actual!=stock:
						push_error("Visibility mismatch "+str([point,speed]));quit(1);return
					count+=1
	# Directly straddle the exact motion-blur cutoff at a centered pixel.
	for distance: float in [0.25,1.0,3.0,12.0]:
		for epsilon: float in [-1.0e-10,0.0,1.0e-10]:
			for sign: float in [-1.0,1.0]:
				var speed:=sign*(C.MAX_BLUR_PX*distance/(C.INTRINSICS.fx*C.EXPOSURE_S)+epsilon)
				var expected:=not C._sample([0.0,distance,0.0],[0.0,0.0,0.0],[speed,0.0,0.0]).has("reason")
				if C._visible_known_pinhole(0.0,0.0,distance,speed,0.0,0.0)!=expected:
					push_error("Blur boundary mismatch");quit(1);return
				count+=1
	var samples:Array[Array]=[]
	for n in 2400:
		var center:Array=[float((n%3-1)*3),12.0,2.0]
		var origin:Array=[center[0]+sin(n*.731)*5.0,12.0-(.001+fposmod(n*.173,12.0)),2.0+cos(n*.193)]
		var velocity:Array=[sin(n*.17)*9.0,cos(n*.22)*6.0,sin(n*.13)]
		if C._visible_cells_shared(center,origin,velocity)!=_stock_cells(center,origin,velocity):
			push_error("Cell mismatch "+str(n));quit(1);return
		if C.capture("test","facade-a",center,origin,velocity,12.0)!=_stock_capture(center,origin,velocity):
			push_error("Capture record mismatch "+str(n));quit(1);return
		samples.append([center,origin,velocity])
	# Stationary whole-panel fast path: compare all original sample
	# decisions at the frame boundaries, both guard thresholds and ENU
	# translation. The near-boundary partial cases must not become full.
	var stationary_count := 0
	var complete_count := 0
	var partial_count := 0
	for center: Array in [[0.0,0.0,0.0],[999999.0,0.0,-999999.0],[.25,0.0,-.25]]:
		for forward: float in [0.0,-1.0,1e-155,1e-151,1e-150,0.25,1.0,2.0,12.0,1e150,1e151,1e154,1e308,INF,NAN]:
			for edge_x: float in [-1.00000001,-1.0,-.99999999,0.0,.99999999,1.0,1.00000001]:
				for edge_z: float in [-.75000001,-.75,-.74999999,0.0,.74999999,.75,.75000001]:
					var origin: Array = [center[0]+edge_x*forward,-forward,center[2]+edge_z*forward]
					var still := [0.0,-0.0,0.0]
					var expected := _stock_cells(center,origin,still)
					var actual := C._visible_cells_shared(center,origin,still)
					if actual != expected:
						push_error("Stationary panel mismatch "+str([center,origin]));quit(1);return
					if center[0] == floorf(center[0]) and center[2] == floorf(center[2]) and is_finite(origin[0]) and is_finite(origin[1]) and is_finite(origin[2]):
						if var_to_bytes(C.capture("test","facade-a",center,origin,still,12.0)) != var_to_bytes(_stock_capture(center,origin,still)):
							push_error("Stationary capture record mismatch");quit(1);return
					if expected.size()==4:complete_count+=1
					elif not expected.is_empty():partial_count+=1
					stationary_count+=1
	# Ordinary stationary captures near all four image edges, with
	# both full and clipped columns/rows and an independent full record.
	for n in 2400:
		var center:Array=[float((n%3-1)*3),12.0,2.0]
		var d:=0.8+fposmod(n*0.037,2.2)
		var origin:Array=[center[0]+sin(n*.731)*d*.98,12.0-d,2.0+cos(n*.193)*d*.74]
		var still: Array = [0.0,0.0,0.0]
		var expected:=_stock_cells(center,origin,still)
		if C._visible_cells_shared(center,origin,still)!=expected or \
				var_to_bytes(C.capture("test","facade-a",center,origin,still,12.0))!=var_to_bytes(_stock_capture(center,origin,still)):
			push_error("Stationary clipping record mismatch "+str(n));quit(1);return
		if expected.size()==4:complete_count+=1
		elif not expected.is_empty():partial_count+=1
		stationary_count+=1
	if complete_count==0 or partial_count==0:
		push_error("Stationary witness must exercise full and partial visibility");quit(1);return
	print("GSA_OTA_FACADE_STATIONARY_PANEL_EXACT_PASS ",stationary_count)
	print("GSA_OTA_FACADE_VISIBILITY_EXACT_PASS ",count," ",samples.size())
	if not _inverse_witness():quit(1);return
	if "--benchmark" in OS.get_cmdline_user_args():
		for mode in ["visibility","capture"]:
			for stock in [true,false,false,true,true,false,false,true]:
				var start:=Time.get_ticks_usec()
				var checksum:=0
				for repeat in 8:
					for row in samples:
						if mode=="visibility":
							var cells:=_stock_cells(row[0],row[1],row[2]) if stock else C._visible_cells_shared(row[0],row[1],row[2])
							checksum+=cells.size()
						else:
							var result:=_stock_capture(row[0],row[1],row[2]) if stock else C.capture("test","facade-a",row[0],row[1],row[2],12.0)
							checksum+=result.get("cells",[]).size()
				print(mode," ","base" if stock else "candidate"," ",float(Time.get_ticks_usec()-start)/1000.0," ",checksum)
	quit()


func _stock_ray(o:Dictionary)->Dictionary:
	var r:=Camera.ray(C.INTRINSICS,o.pixel)
	if r.has("reason"):return r
	var d:Array=r.direction
	return {"origin":o.center_enu_m,"direction":[d[0],d[2],-d[1]]}

func _inverse_witness() -> bool:
	var cases:Array=[null,[],[1],[1,2,3],[true,2],["1",2],[NAN,0],[0,INF],[-INF,0],Vector2(1,2),PackedFloat64Array([1,2])]
	for x in [-1.0,-1e-300,0.0,1e-300,0.25,159.99999999999997,160.0,160.00000000000003,319.99999999999994,320.0,1e308]:
		for y in [-1.0,-1e-300,0.0,1e-300,0.25,119.99999999999999,120.0,120.00000000000001,239.99999999999997,240.0,1e308]:
			cases.append([x,y])
			cases.append(PackedFloat64Array([x,y]))
	for i in 30000:
		cases.append([fposmod(i*.83917,320.0),fposmod(i*.71579,240.0)])
	var count:=0
	for pixel in cases:
		var o:Dictionary={"pixel":pixel,"center_enu_m":[float(count),-0.0,1.25]}
		if var_to_bytes(_stock_ray(o)) != var_to_bytes(C.make_ray(o)):
			push_error("Inverse mismatch "+str(pixel));return false
		count+=1
	print("GSA_OTA_FACADE_FIXED_INVERSE_EXACT_PASS ",count)
	return true
