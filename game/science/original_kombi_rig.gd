extends RefCounted
## Detached planning reference, not live HIST-06 tunnel acceptance.
const MOUNTS = [
	["slot_gnss_primary",8,450],["slot_imu_core",10,550],["slot_computer",105,4000],
	["slot_storage",20,1400],["slot_power",35,10500],["slot_lidar_a",10,4200],
	["slot_wheel_dmi",6,380],["slot_cam_360",38,1900]]
static func _finite(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v))
static func _whole(v: Variant) -> bool:
	return _finite(v) and floorf(float(v)) == float(v)
static func units(v: Variant) -> int:
	if not _whole(v) or v < 0 or v > 1e12:
		return -1
	return ceili(float(v)/1000.0)
static func configure(r: Dictionary) -> Dictionary:
	if not _whole(r.get("player_level")) or r.player_level < 0 or not _whole(r.get("lidar_grade")) or r.lidar_grade < 4 or r.lidar_grade > 6:
		return {}
	for k: String in ["include_dmi","include_dual","include_panorama"]:
		if not r.get(k) is bool:
			return {}
	var reason := "kombi.rig.configured"
	if r.player_level < r.lidar_grade or r.lidar_grade > 4:
		reason = "kombi.error.lidar_l%d_requires_level_%d" % [r.lidar_grade,r.lidar_grade]
	elif r.include_dual:
		reason = "kombi.error.dual_antenna_requires_level_5"
	var ok := reason == "kombi.rig.configured"
	var count := 0
	var watts := 0
	var grams := 0
	if ok:
		for m: Array in MOUNTS:
			if (r.include_dmi or m[0] != "slot_wheel_dmi") and (r.include_panorama or m[0] != "slot_cam_360"):
				count += 1
				watts += int(m[1])
				grams += int(m[2])
	return {"success":ok,"reason":reason,"mount_count":count,"power_w":watts,"weight_g":grams,
		"wheel_dmi":ok and r.include_dmi,"dual_heading":false,"supports_ppk":ok,
		"capabilities":["lidar_l4","dmi","imu_tatica","ppk"] if ok else []}
static func _ties_even(v: float) -> int:
	var low := floori(v)
	var fraction := v-float(low)
	return low+1 if fraction>0.5 or (fraction==0.5 and low%2!=0) else low
static func replay(r: Dictionary) -> Dictionary:
	if not r.get("segments") is Array or r.segments.is_empty() or r.segments.size()>1024 or not _finite(r.get("returns_per_s")) or r.returns_per_s<0 or not _finite(r.get("unload_stop_s")) or r.unload_stop_s<0 or not r.get("unload_after_indices") is Array:
		return {}
	var unload := {}
	for idx: Variant in r.unload_after_indices:
		if not _whole(idx) or idx<0 or idx>=r.segments.size():
			return {}
		unload[int(idx)] = true
	var distance := 0.0
	var elapsed := 0.0
	var blackout := 0.0
	var total := 0
	var pending := 0
	var peak := 0
	var ids: Array = []
	var reason := "kombi.corridor.completed"
	for i: int in r.segments.size():
		var s: Variant = r.segments[i]
		if not s is Dictionary or not s.get("id") is String or s.id.strip_edges().is_empty() or not _finite(s.get("length_m")) or s.length_m<=0 or not _finite(s.get("speed_mps")) or s.speed_mps<=0 or not _whole(s.get("passes")) or s.passes<=0 or not s.get("blackout") is bool:
			return {}
		if s.speed_mps>16+1e-6:
			reason = "kombi.error.segment_speed_exceeds_platform_limit"
			break
		var dist := float(s.length_m)*float(s.passes)
		var dt := dist/float(s.speed_mps)
		var product := dt*float(r.returns_per_s)
		if not is_finite(product) or product>1e12 or not is_finite(dt) or not is_finite(dist):
			return {}
		var returns := _ties_even(product)
		distance += dist
		elapsed += dt
		if s.blackout:
			blackout += dt
		total += returns
		pending += returns
		var used := units(pending)
		if used<0:
			return {}
		peak = maxi(peak,used)
		if used>4000:
			reason="kombi.error.storage_capacity_exceeded"
			break
		if elapsed>3600+1e-9:
			reason="kombi.error.autonomy_exhausted"
			break
		if unload.has(i):
			elapsed+=float(r.unload_stop_s)
			if elapsed>3600+1e-9:
				reason="kombi.error.autonomy_exhausted"
				break
			pending=0
			ids.append(s.id)
	return {"success":reason=="kombi.corridor.completed","reason":reason,"distance_m":distance,"elapsed_s":elapsed,
		"remaining_autonomy_s":maxf(0,3600-elapsed),"total_returns":total,"peak_storage":peak,"pending_storage":units(pending),
		"blackout_s":blackout,"autonomy_ok":elapsed<=3600+1e-9,"storage_ok":peak<=4000,"unload_after_ids":ids}
