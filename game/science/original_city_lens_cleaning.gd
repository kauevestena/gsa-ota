extends RefCounted
## Prepared received-event trace; no live weather, warning or camera input.
const SPLATTER := {"mud":.28,"flyer":.35,"pigeon":.16,"paint":.45}

static func _finite(value:Variant)->bool:
	return (value is float or value is int) and is_finite(float(value))

static func _fraction(value:Variant)->bool:
	return _finite(value) and float(value)>=0.0 and float(value)<=1.0

static func sequence(r:Dictionary)->Array:
	if not _fraction(r.get("initial_obstruction")) or not r.get("steps") is Array or r.steps.size()>1000:
		return []
	var obstruction:=float(r.initial_obstruction)
	var elapsed:=0.0
	var requested:=false
	var result:Array=[]
	for s:Variant in r.steps:
		if not s is Dictionary:return []
		var cleaned:=false
		match s.get("operation"):
			"request":requested=true
			"splatter":
				if not SPLATTER.has(s.get("event")):return []
				obstruction=minf(1.0,obstruction+float(SPLATTER[s.event]))
				elapsed=0.0
			"tick":
				if not _finite(s.get("dt_s")) or s.dt_s<0 or not _finite(s.get("speed_mps")) or not s.get("held") is bool or not s.get("warning") is bool:
					return []
				if s.warning or obstruction<=0.0 or not (requested or s.held) or absf(float(s.speed_mps))>=.1:
					elapsed=0.0
				else:
					elapsed+=float(s.dt_s)
					if elapsed+1e-9>=3.0:
						obstruction=0.0
						elapsed=3.0
						requested=false
						cleaned=true
			_:return []
		result.append([obstruction,elapsed,requested,cleaned])
	return result

static func tracker_snapshot(obstruction:Variant,elapsed:Variant)->Dictionary:
	if not _fraction(obstruction) or not _finite(elapsed) or elapsed<0.0 or elapsed>3.0:return {}
	return {"lens_obstruction":obstruction}

static func restore_tracker(record:Dictionary)->Dictionary:
	if not _fraction(record.get("lens_obstruction")):return {}
	return {"obstruction":record.lens_obstruction,"cleaning_seconds":0.0}
