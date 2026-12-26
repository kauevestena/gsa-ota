extends RefCounted
## Detached original engineering van reference; never changes ownership, capture or mascot state.
const MOUNTS = [
	["slot_gnss_primary",8,450],["slot_gnss_secondary",8,450],["slot_imu_core",10,550],
	["slot_wheel_dmi",6,380],["slot_computer",120,4500],["slot_storage",25,1500],
	["slot_power",80,12000],["slot_cam_360",40,2100],["slot_pavement_cam_a",30,1400],
	["slot_pavement_cam_b",30,1400],["slot_lidar_a",24,4300],["slot_lidar_b",24,4300]]
const PLATFORMS = ["handcart","bicycle","scooter","car","kombi","pickup","van"]

static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func _whole(value: Variant) -> bool:
	return _finite(value) and floorf(float(value)) == float(value)

static func mascot() -> Dictionary:
	return {"retired_dashboard_mascot":true,"injured":false,"stress":0,
		"feeds_stabilization_error":false,"bobble_visual_only":true,"note_key":"mascot.gimbalina.van_retired_happy"}

static func configure(level: Variant) -> Dictionary:
	if not _whole(level) or level < 0:
		return {}
	var ok: bool = level >= 6
	var watts := 0
	var grams := 0
	var count := 0
	var lidar: Array = []
	var pavement: Array = []
	if ok:
		for mount: Array in MOUNTS:
			count += 1
			watts += int(mount[1])
			grams += int(mount[2])
			if mount[0].begins_with("slot_lidar_"):
				lidar.append(mount[0])
			if mount[0].begins_with("slot_pavement_cam_"):
				pavement.append(mount[0])
	return {"level":int(level),"expected_success":ok,
		"reason":"van.rig.configured" if ok else "van.error.platform_requires_level_6",
		"mount_count":count,"power_w":watts,"weight_g":grams,"lidar_slots":lidar,
		"pavement_slots":pavement,"panoramic":ok,"dual_heading":ok,"wheel_dmi":ok}

static func preserves_fleet(owned: Array) -> bool:
	for id: String in PLATFORMS:
		if not owned.has(id):
			return false
	return true

static func _rounded(v: float) -> float:
	var scaled := v*1000.0
	var base := floorf(scaled)
	var fraction := scaled-base
	if fraction > 0.5 or (fraction == 0.5 and fmod(base,2.0) != 0.0):
		base += 1.0
	return base/1000.0

static func replay(row: Dictionary) -> Dictionary:
	for key: String in ["distance_m","target_speed_mps","storage_per_s","initial_used_storage","initial_used_autonomy_s"]:
		if not _finite(row.get(key)):
			return {}
	if row.distance_m <= 0 or row.target_speed_mps <= 0 \
			or not _whole(row.storage_per_s) or row.storage_per_s < 0 or row.storage_per_s > 1e9 \
			or not _whole(row.initial_used_storage) or row.initial_used_storage < 0 or row.initial_used_storage > 16000 \
			or row.initial_used_autonomy_s < 0 or row.initial_used_autonomy_s > 5400:
		return {}
	var speed := minf(float(row.target_speed_mps),18.0)
	var remainder := float(row.distance_m)
	var distance := 0.0
	var elapsed := 0.0
	var autonomy := 5400.0-float(row.initial_used_autonomy_s)
	var used := int(row.initial_used_storage)
	var reason: Variant = null
	for _i in 10802:
		if remainder <= 1e-6:
			break
		if autonomy <= 0:
			reason = "van.capture_stopped.autonomy_exhausted"
			break
		if used >= 16000:
			reason = "van.capture_stopped.virtual_storage_full"
			break
		var step := minf(0.5,minf(remainder/speed,autonomy))
		var cost := ceili(float(row.storage_per_s)*step)
		if used+cost > 16000:
			used = 16000
			reason = "van.capture_stopped.virtual_storage_full"
			break
		var travel := speed*step
		distance += travel
		remainder = maxf(0.0,remainder-travel)
		elapsed += step
		autonomy = maxf(0.0,autonomy-step)
		used += cost
	if remainder > 1e-6 and reason == null:
		return {}
	return {"completed":reason == null,"reason":reason,"distance_m":_rounded(distance),"elapsed_s":_rounded(elapsed),
		"peak_speed_mps":speed,"consumed_storage":used,"remaining_autonomy_s":_rounded(autonomy)}
