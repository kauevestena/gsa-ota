extends RefCounted
## Prepared original model, never live vehicle controls or acquisition.
const MOUNTS = [
	["slot_gnss_primary",8,450],["slot_gnss_secondary",8,450],["slot_imu_core",10,550],
	["slot_wheel_dmi",6,380],["slot_computer",110,4200],["slot_storage",22,1500],
	["slot_power",40,11000],["slot_roof_cam_a",20,950],["slot_lidar_a",16,4100],["slot_lidar_b",16,4100]]
static func _finite(v: Variant) -> bool:
	return (v is int or v is float) and is_finite(float(v))
static func configure(level: Variant) -> Dictionary:
	if not _finite(level) or floorf(float(level)) != float(level) or level < 0:
		return {}
	var ok: bool = level >= 5
	var count := 0
	var watts := 0
	var grams := 0
	var lidar: Array = []
	if ok:
		for m: Array in MOUNTS:
			count += 1
			watts += int(m[1])
			grams += int(m[2])
			if m[0].begins_with("slot_lidar_"):
				lidar.append(m[0])
	return {"level":int(level),"expected_success":ok,"reason":"pickup.rig.ready" if ok else "pickup.error.platform_requires_level_5",
		"mount_count":count,"power_w":watts,"weight_g":grams,"lidar_slots":lidar,"dual_heading":ok,"wheel_dmi":ok}
static func step(r: Dictionary) -> Dictionary:
	if not r.get("four_wheel_drive") is bool:
		return {}
	for k: String in ["initial_speed_mps","dt_s","slope_rad","surface_grip","throttle"]:
		if not _finite(r.get(k)):
			return {}
	if r.initial_speed_mps < 0 or r.initial_speed_mps > 20 or r.dt_s <= 0 or r.surface_grip <= 0:
		return {}
	var throttle := clampf(float(r.throttle),0,1)
	var grip := float(r.surface_grip)
	var effective := grip*(1.65 if r.four_wheel_drive else 0.48)
	var traction := 6.0*effective
	var slope := sin(float(r.slope_rad))
	var resistance := 9.81*slope
	var request := throttle*6.0*(0.4+0.6*minf(1.2,grip))
	var slip := clampf(1.0-minf(1.0,effective/maxf(0.25,1.0+absf(slope)*2.5)),0.01,0.95)
	var stall := traction < 1.02*resistance
	var speed := float(r.initial_speed_mps)
	var dt := float(r.dt_s)
	var acceleration := traction-resistance if stall else minf(request,traction)-resistance*0.45-speed*0.14
	var cap := 20.0*clampf(grip*(1.05 if r.four_wheel_drive else 0.85),0.35,1.0)
	var next := clampf(speed+acceleration*dt,0.0,cap)
	return {"speed_mps":next,"distance_m":next*dt,"slip_ratio":slip,"stalled":stall and next<=0.05,
		"autonomy_debit_s":dt*(1.0 if throttle>0 else 0.25)}
