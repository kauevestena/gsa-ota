extends RefCounted
## Prepared original reference only; no truth inputs or output reach a live estimator.
static func wheel(case: Dictionary, constants: Dictionary) -> Dictionary:
	var wet: bool = case.wet_road
	var sigma: float = constants.base_sigma_m_s * (sqrt(float(constants.wet_longitudinal_variance_multiplier)) if wet else 1.0)
	var measured := float(case.prepared_true_speed_m_s) * (1.0 + float(case.prepared_scale_error))
	if wet:
		measured *= 1.0 - minf(case.requested_slip_fraction,constants.max_wet_slip_fraction)
	measured += float(constants.base_sigma_m_s) * float(case.prepared_standard_normal_draw)
	if wet and case.wet_lockup:
		measured = 0.0
	return {"measured_speed_m_s":measured,"longitudinal_sigma_m_s":sigma,
		"longitudinal_variance_m2_s2":sigma*sigma,"nominal_scale_factor":1.0,"wet_variance_inflated":wet}

static func _norm(values: Array) -> float:
	var sum := 0.0
	for component: float in values:
		sum += component*component
	return sqrt(sum)

static func zupt(scenario: Dictionary, constants: Dictionary) -> Array[Dictionary]:
	var duration := 0.0
	var result: Array[Dictionary] = []
	for step: Dictionary in scenario.steps:
		var qualifies := absf(step.dmi_m_s) < float(constants.speed_limit_m_s) \
			and _norm(step.gyro_rad_s) < float(constants.gyro_limit_rad_s) \
			and absf(_norm(step.specific_force_m_s2)-float(constants.gravity_m_s2)) < float(constants.force_delta_limit_m_s2)
		for i in int(step.count):
			duration = duration + float(step.dt_s) if qualifies else 0.0
		result.append({"triggered":duration+float(constants.duration_tolerance_s)>=float(constants.duration_s),"duration_s":duration})
	return result
