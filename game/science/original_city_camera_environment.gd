extends RefCounted
## Detached original city shutter reference, not live weather or mission QC.
static func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

static func _fraction(value: Variant) -> bool:
	return _finite(value) and float(value)>=0.0 and float(value)<=1.0

static func evaluate(s: Dictionary) -> Dictionary:
	if not s.get("is_night") is bool or not s.get("is_raining") is bool \
			or not _fraction(s.get("rain_intensity")) or not _finite(s.get("speed_mps")) \
			or not _fraction(s.get("persistent_obstruction_fraction")):
		return {}
	var rain:float=float(s.rain_intensity)*minf(.4,.12+.04*absf(float(s.speed_mps))) if s.is_raining else 0.0
	var effective:=minf(1.0,float(s.persistent_obstruction_fraction)+rain)
	return {"is_night":s.is_night,"sun_angle_radians":PI/3.0,"base_clipping_fraction":.02,
		"base_obstruction_fraction":0.0,"transient_rain_obstruction_fraction":rain,
		"effective_obstruction_fraction":effective,"lens_obstruction_exceeded":effective>.2}
