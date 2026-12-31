extends SceneTree
const Camera = preload("res://science/camera_kernel.gd")
const Capture = preload("res://science/facade_capture.gd")
const Contract = preload("res://science/facade_contract.gd")
const Job = preload("res://training/facade_job.gd")

func _old(a: Dictionary,b: Dictionary,max_forward_m: float=INF) -> Dictionary:
	if is_nan(max_forward_m) or max_forward_m <= 0.0:
		return {"reason":"invalid_input"}
	for view in [a,b]:
		if not Camera._valid_vector(view.get("origin"),3) or not Camera._valid_vector(view.get("direction"),3):
			return {"reason":"invalid_input"}
	var u := Camera._unit(PackedFloat64Array(a.direction))
	var v := Camera._unit(PackedFloat64Array(b.direction))
	if u.is_empty() or v.is_empty():return {"reason":"invalid_direction"}
	var base:=PackedFloat64Array()
	for i in range(3):base.append(float(b.origin[i])-float(a.origin[i]))
	if not is_finite(Camera._length(base)):return {"reason":"invalid_input"}
	if Camera._length(base)<=1e-9:return {"reason":"coincident_views"}
	var c:=clampf(Camera._dot(u,v),-1.0,1.0)
	if Camera._insufficient_parallax(c):return {"reason":"insufficient_parallax"}
	var d:=Camera._dot(u,base)
	var e:=Camera._dot(v,base)
	var denominator:=1.0-c*c
	var s:=(d-c*e)/denominator
	var t:=(c*d-e)/denominator
	if not is_finite(s) or not is_finite(t):return {"reason":"invalid_input"}
	if s<=0 or t<=0:return {"reason":"behind_ray"}
	if s>max_forward_m or t>max_forward_m:return {"reason":"outside_range"}
	var midpoint:Array[float]=[]
	var separation:=PackedFloat64Array()
	for i in range(3):
		var left:=s*u[i]
		var right:=base[i]+t*v[i]
		midpoint.append(float(a.origin[i])+0.5*(left+right))
		separation.append(left-right)
	if not Camera._valid_vector(midpoint,3) or not is_finite(Camera._length(separation)):return {"reason":"invalid_input"}
	return {"enu_m":midpoint,"ray_separation_m":Camera._length(separation)}

func _same(a: Dictionary,b: Dictionary) -> bool:
	return var_to_bytes(a)==var_to_bytes(b)

func _initialize() -> void:
	var rays:Array[Dictionary]=[]
	for i in 40:
		var origin:Array=[-8.0+float(i)*0.4,0.0,1.4+float(i%3)*0.2]
		var record:=Capture.capture(str(i),"facade-b",Job.SCENE["facade-b"],origin,[0.0,0.0,0.0],float(i))
		if not record.has("reason"):rays.append(Capture.make_ray(record))
	if rays.size()!=40:return _fail("Expected all original synthetic captures")
	var pairs:=0
	for i in rays.size():
		for j in rays.size():
			for limit in [INF,5.0,250.0]:
				var actual:=Camera.triangulate(rays[i],rays[j],limit)
				if not _same(_old(rays[i],rays[j],limit),actual):return _fail("public ray pair mismatch")
				pairs+=1
	var cases:Array=[
		[{"origin":[0,0,0],"direction":[0,0,0]},rays[0],INF],
		[{"origin":[NAN,0,0],"direction":[1,0,0]},rays[0],INF],
		[{"origin":[1e308,0,0],"direction":[1,0,0]},{"origin":[-1e308,0,0],"direction":[0,1,0]},INF],
		[{"origin":PackedFloat64Array([0,0,0]),"direction":PackedFloat64Array([1,1,0])},rays[0],INF],
		[rays[0],rays[1],0.0],[rays[0],rays[1],NAN]]
	for angle in [4.9,5.0,5.1,174.9,175.0,175.1]:
		cases.append([{"origin":[0,0,0],"direction":[1,0,0]},{"origin":[0,1,0],"direction":[cos(deg_to_rad(angle)),-sin(deg_to_rad(angle)),0]},250.0])
	for c:Array in cases:
		if not _same(_old(c[0],c[1],c[2]),Camera.triangulate(c[0],c[1],c[2])):
			return _fail("boundary/rejection mismatch")
		pairs+=1
	# Recompute the legacy widest baseline, ascending i,j, on every retained prefix.
	for ordering in 3:
		var session:=Contract.new()
		var observations:Array[Dictionary]=[]
		for slot in 40:
			var i := slot if ordering == 0 else (39-slot if ordering == 1 else (slot*17)%40)
			var origin:Array=[-8.0+float(i)*0.4,0.0,1.4+float(i%3)*0.2]
			var record:=Capture.capture(str(i),"facade-b",Job.SCENE["facade-b"],origin,[0.0,0.0,0.0],float(i))
			if record.has("reason") or session.submit(record)!="accepted":return _fail("capture admission")
			observations.append(Capture.make_ray(record))
			var product:=session.process()
			var best:Dictionary={}
			var baseline:=0.0
			for a in observations.size():
				for b in range(a+1,observations.size()):
					var x:float=observations[b].origin[0]-observations[a].origin[0]
					var y:float=observations[b].origin[1]-observations[a].origin[1]
					var z:float=observations[b].origin[2]-observations[a].origin[2]
					var ds:=x*x+y*y+z*z
					if ds<1.0 or ds<=baseline:continue
					var fitted:=_old(observations[a],observations[b])
					if fitted.get("ray_separation_m",INF)<=0.10:
						best=fitted
						baseline=ds
			if best.is_empty():
				if product.points.has("facade-b"):return _fail("unexpected fitted point")
			elif not product.points.has("facade-b") or var_to_bytes(product.points["facade-b"])!=var_to_bytes(best.enu_m):
				return _fail("incremental fit mismatch")
	# The origin cache preserves Variant arithmetic, including exact int-int
	# differences above 2^53, instead of narrowing to a floating vector.
	var ordinary: Array = []
	var parallel: Array = []
	var mixed: Array = []
	for i in 120:
		var origin := [-8.0 + float(i) * 0.12, 0.0, 1.4 + float(i % 3) * 0.2]
		var obs := Capture.capture(str(i), "facade-b", Job.SCENE["facade-b"], origin, [0., 0., 0.], float(i))
		if obs.has("reason"):
			return _fail("Origin screening fixture lacks capture")
		ordinary.append(Capture.make_ray(obs))
		parallel.append({"origin": origin.duplicate(), "direction": [0., 1., 0.]})
		var e: Variant = 9007199254740992 + i if i % 2 == 0 else 9007199254740992.0 + i
		mixed.append({"origin": [e, i - 60, i % 4], "direction": [0.02 * (i % 3), 1., -0.02 * (i % 5)]})
	# Scalar baseline and separation components must match the independent
	# original array-based public solver byte-for-byte, not just its verdict.
	var scalar_pairs := 0
	for i in ordinary.size():
		for j in range(i + 1, ordinary.size()):
			if not _same(_old(ordinary[i], ordinary[j]), Camera.triangulate(ordinary[i], ordinary[j])):
				return _fail("Scalar ray pair changed the original binary64 report")
			scalar_pairs += 1
	# At large coordinates retain original subtraction order and midpoint.
	for shift: float in [-7400836.0, 7400836.0, 1.0e12]:
		for i in [0, 31, 70]:
			var a: Dictionary = ordinary[i].duplicate(true)
			var b: Dictionary = ordinary[i+30].duplicate(true)
			for k in 3:
				a.origin[k] += shift
				b.origin[k] += shift
			if not _same(_old(a,b,250.0), Camera.triangulate(a,b,250.0)):
				return _fail("Scalar ray pair changed translated ENU")
			scalar_pairs += 1
	print("GSA_OTA_TRIANGULATE_SCALAR_EXACT_PASS %d" % scalar_pairs)
	var matched := 0
	for collection: Array in [ordinary, parallel, mixed]:
		var fit := Contract.FeatureFit.new()
		for i in collection.size():
			fit.append_ray(collection[i])
			if (i + 1) % 20 != 0:
				continue
			var winner := {}
			var baseline := 0.0
			var first := -1
			for a in i + 1:
				for b in range(a + 1, i + 1):
					var x: float = collection[b].origin[0] - collection[a].origin[0]
					var y: float = collection[b].origin[1] - collection[a].origin[1]
					var z: float = collection[b].origin[2] - collection[a].origin[2]
					var square := x * x + y * y + z * z
					if square < 1.0 or square <= baseline:
						continue
					var solved := _old(collection[a], collection[b])
					if solved.get("ray_separation_m", INF) <= 0.10:
						winner = solved
						baseline = square
						first = a
			if not _same(winner, fit.best) or baseline != fit.baseline_squared or first != fit.first_index:
				return _fail("Cached origin pair screening changed legacy selection")
			matched += 1
	print("GSA_OTA_FACADE_ORIGIN_PAIR_SCREEN_PASS %d" % matched)
	print("GSA_OTA_FACADE_UNIT_REUSE_EXACT_PASS ",pairs," 120")
	if "--benchmark" in OS.get_cmdline_user_args():
		for rep in 4:
			var start:=Time.get_ticks_usec()
			var sum:=0.0
			for i in 1500:
				var fit:=Contract.FeatureFit.new()
				for ray in rays:fit.append_ray(ray)
				sum+=fit.best.get("enu_m",[0.0])[0]
			print("FIT ",Time.get_ticks_usec()-start," ",sum)
	quit()

func _fail(message: String) -> void:
	printerr(message);quit(1)
