extends RefCounted
## Detached schedule; not a live scanner, renderer or accepted-return estimate.
static func _finite(n: Variant) -> bool:
	return (n is int or n is float) and is_finite(float(n))
static func _whole(n: Variant) -> bool:
	return _finite(n) and float(n)==floorf(float(n))
static func _even(n: float) -> int:
	var low:=floori(n)
	var fraction:=n-float(low)
	return low+1 if fraction>.5 or (fraction==.5 and low%2!=0) else low
static func nearest(epoch: Variant,snaps: Variant) -> Dictionary:
	if not _finite(epoch) or not snaps is Array:
		return {}
	var best: Variant=null
	var skew:=INF
	for row: Variant in snaps:
		if not row is Array or row.size()!=2 or not row[0] is String or not _finite(row[1]):
			return {}
		var delta:=absf(float(row[1])-float(epoch))
		if delta<=.05+1e-9 and delta<skew:
			best=row[0]
			skew=delta
	return {"selected":best,"dropped":int(best==null)}
static func schedule(r: Dictionary) -> Dictionary:
	if not _whole(r.get("render_fps")) or r.render_fps<=0 or r.render_fps>240 or not _finite(r.get("duration_s")) or r.duration_s<=0 or r.duration_s>360 or not r.get("trajectory_window") is Array or r.trajectory_window.size()!=2 or not r.get("snapshots") is Array:
		return {}
	var lo: Variant=r.trajectory_window[0]
	var hi: Variant=r.trajectory_window[1]
	if not _finite(lo) or not _finite(hi) or lo>hi:
		return {}
	for row: Variant in r.snapshots:
		if not row is Array or row.size()!=2 or not row[0] is String or not _finite(row[1]):
			return {}
	var count:=_even(float(r.duration_s)*float(r.render_fps))
	var t:=0.0
	var times:Array=[]
	var drops:=0
	for tick: int in count:
		while t<=float(tick+1)*(1.0/float(r.render_fps))+1e-9 and t<float(r.duration_s)-1e-9:
			if t<float(lo) or t>float(hi):
				break
			if not r.snapshots.is_empty():
				drops+=int(nearest(t,r.snapshots).dropped)
			times.append(float(_even(t*1e6))/1e6)
			t+=1.0/5.0
	return {"render_ticks":count,"scan_times_s":times,"scan_count":times.size(),"scheduled_primary_rays":times.size()*3200,"expired_snapshot_epochs":drops}
