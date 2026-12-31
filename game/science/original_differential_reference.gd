extends RefCounted
## Prepared source-pinned DGNSS and PPK references, not live receiver or mission state.
## gsa-spec #250, #251 and #252. Interpolation availability is an explicit input.

static func _finite(n: Variant) -> bool:
	return (n is int or n is float) and is_finite(float(n))

static func _openness(n: Variant) -> bool:
	return _finite(n) and n >= 0.0 and n <= 1.0

static func _vector(v: Variant) -> bool:
	return v is Array and v.size() == 3 and _finite(v[0]) and _finite(v[1]) and _finite(v[2])

static func rental(input: Dictionary) -> Dictionary:
	var balance: Variant = input.get("balance_coords")
	var minimum: Variant = input.get("minimum_openness")
	if not _finite(balance) or balance < 0 or balance > 2147483647 or balance != floorf(balance) \
			or not _openness(minimum) or not input.get("calm") is bool or not input.get("apply_calm_subsidy") is bool:
		return {}
	var fee := 0 if input.calm and input.apply_calm_subsidy and balance < 50 else 20
	var reason: Variant = null
	if minimum < 0.8:
		reason = "gnss.dgnss.base_unavailable"
	elif balance < fee:
		reason = "ledger.error.insufficient_funds"
	var ok := reason == null
	return {"effective_fee_coords": fee, "succeeded": ok, "reason_key": reason,
		"balance_after_reference": balance - (fee if ok else 0), "base_spec_returned": ok}

static func recording(mark: Dictionary, input: Dictionary) -> Variant:
	if not _finite(mark.get("window_start_s")) or not _finite(mark.get("window_end_s")) \
			or mark.window_start_s > mark.window_end_s or not _finite(input.get("timestamp_s")) \
			or not _openness(input.get("base_openness")) or not _openness(input.get("mark_minimum_openness")) \
			or not input.get("observation_available") is bool or not input.get("measured_position_present") is bool:
		return null
	return input.timestamp_s >= mark.window_start_s and input.timestamp_s <= mark.window_end_s \
		and input.base_openness >= maxf(0.8, input.mark_minimum_openness) \
		and input.observation_available and input.measured_position_present

static func base_correction(known: Array, measured: Array) -> Array:
	if not _vector(known) or not _vector(measured):
		return []
	var result: Array = []
	for i in 3:
		var d: float = float(known[i]) - float(measured[i])
		if not is_finite(d):
			return []
		result.append(d)
	return result

static func rover_gate(mark: Dictionary, log_mark_id: String, input: Dictionary) -> Dictionary:
	if not mark.get("mark_id") is String or mark.mark_id.is_empty() or mark.mark_id != log_mark_id:
		return {}
	if not _finite(mark.get("window_start_s")) or not _finite(mark.get("window_end_s")) \
			or mark.window_start_s > mark.window_end_s or not _finite(input.get("timestamp_s")) \
			or not input.get("rover_available") is bool or not input.get("rover_position_present") is bool \
			or not input.get("base_interpolation_available") is bool:
		return {}
	var baseline := 0.0
	var sigma := 0.0
	var reason: Variant = null
	if not input.rover_available or not input.rover_position_present:
		reason = "gnss.dgnss.rover_unavailable"
	else:
		var p: Variant = input.get("measured_offset_from_known_base_enu")
		if not _vector(p):
			return {}
		baseline = sqrt(float(p[0]) * float(p[0]) + float(p[1]) * float(p[1]))
		sigma = 0.02 * (baseline / 1000.0)
		if not is_finite(baseline) or not is_finite(sigma):
			return {}
		if input.timestamp_s < mark.window_start_s or input.timestamp_s > mark.window_end_s:
			reason = "gnss.dgnss.outside_operating_window"
		elif not input.base_interpolation_available:
			reason = "gnss.dgnss.base_unavailable"
		elif baseline > 10000:
			reason = "gnss.dgnss.excessive_baseline_decorrelation"
	var ok := reason == null
	return {"baseline_m": baseline, "residual_sigma_m": sigma, "differential_applied": ok,
		"fallback_reason_key": reason, "original_observation_retained": not ok}

static func zero_horizontal_example(mark: Array, measured: Array, correction: Array) -> Array:
	if not _vector(mark) or not _vector(measured) or not _vector(correction) \
			or mark[0] != measured[0] or mark[1] != measured[1]:
		return []
	var result: Array = []
	for i in 3:
		var v: float = float(measured[i]) + float(correction[i])
		if not is_finite(v):
			return []
		result.append(v)
	return result

static func ppk_gate(input: Dictionary) -> Dictionary:
	var samples: Variant = input.get("base_samples_s")
	var available := 0
	var matches := 0
	var code: String
	if not input.has("base_samples_s"):
		return {}
	if samples == null or (samples is Array and samples.is_empty()):
		code = "PPK_BASE_LOG_MISSING"
	elif not samples is Array or not input.get("rover_epochs") is Array:
		return {}
	else:
		for i in samples.size():
			if not _finite(samples[i]) or (i > 0 and samples[i] < samples[i - 1]):
				return {}
		var first := INF
		var last := -INF
		for r: Variant in input.rover_epochs:
			if not r is Dictionary or not r.get("live_solution_kind") in ["Unavailable", "Autonomous", "Dgnss", "RtkFloat", "RtkFix"] \
					or not _finite(r.get("timestamp_s")) or not _openness(r.get("openness")) \
					or not _finite(r.get("baseline_m")) or not r.get("interpolation_available") is bool:
				return {}
			if r.live_solution_kind != "Unavailable" and r.openness >= 0.1:
				available += 1
				first = minf(first, r.timestamp_s)
				last = maxf(last, r.timestamp_s)
				if r.interpolation_available and (r.baseline_m < 0 or r.baseline_m <= 10000):
					matches += 1
		if available == 0:
			code = "PPK_NO_AVAILABLE_ROVER_EPOCHS"
		elif matches == 0 or samples[0] > first + 2 or samples[-1] < last - 2:
			code = "PPK_BASE_WINDOW_INCOMPATIBLE"
		else:
			code = "PPK_RTS_COMPLETED"
	var ok := code == "PPK_RTS_COMPLETED"
	return {"diagnostic_code": code, "succeeded": ok, "differential_base_applied": ok,
		"live_trajectory_retained_on_failure": not ok, "available_epochs_before_preflight": available,
		"valid_base_matches_before_preflight": matches}

static func ppk_sigma(input: Dictionary) -> Variant:
	var id: Variant = input.get("profile_id")
	var baseline: Variant = input.get("baseline_m")
	var open: Variant = input.get("openness")
	if not id is String or id.strip_edges().is_empty() or not _finite(baseline) or baseline > 10000 \
			or not _openness(open) or open < 0.1:
		return null
	var phase: bool = id in ["gnss_rtk_fix", "gnss_rtk_float", "gnss_ppk"]
	return ((0.03 if phase else 0.35) + 0.005 * maxf(0.0, baseline) / 1000.0) / maxf(0.5, open)

static func control_gate(input: Dictionary) -> Dictionary:
	var id: Variant = input.get("point_id")
	var reserved: Variant = input.get("reserved_ids")
	if not id is String or id.is_empty() or not input.get("is_checkpoint") is bool or not reserved is Array:
		return {}
	var checkpoint: bool = input.is_checkpoint
	for key: Variant in reserved:
		if not key is String:
			return {}
		if key == id:
			checkpoint = true
	if checkpoint:
		return {"applied": false, "rejected_as_cq_checkpoint": true, "flagged_as_outlier": false,
			"mahalanobis_distance": 0.0, "reason_key": "CQ_CHECKPOINT_FORBIDDEN_IN_ESTIMATION"}
	var sigma: Variant = input.get("declared_sigma_m")
	var p: Variant = input.get("prior_position_covariance_m2")
	var r: Variant = input.get("residual_enu_m")
	if not _finite(sigma) or sigma <= 0 or not _vector(r) or not p is Array or p.size() != 3:
		return {}
	for row: Variant in p:
		if not _vector(row):
			return {}
	var s := [[], [], []]
	var l := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	for i in 3:
		for j in 3:
			if p[i][j] != p[j][i]:
				return {}
			var value: float = float(p[i][j]) + (float(sigma) * float(sigma) if i == j else 0.0)
			if not is_finite(value):
				return {}
			s[i].append(value)
	for i in 3:
		for j in range(i + 1):
			var value: float = s[i][j]
			for k in j:
				value -= l[i][k] * l[j][k]
			if not is_finite(value) or (i == j and value <= 0):
				return {}
			l[i][j] = sqrt(value) if i == j else value / l[j][j]
			if not is_finite(l[i][j]):
				return {}
	var y: Array[float] = []
	var d2 := 0.0
	var axis := false
	for i in 3:
		var value: float = r[i]
		for j in i:
			value -= l[i][j] * y[j]
		y.append(value / l[i][i])
		d2 += y[i] * y[i]
		if absf(r[i]) / sqrt(s[i][i]) > 3.0:
			axis = true
	if not is_finite(d2):
		return {}
	var distance := sqrt(maxf(0.0, d2))
	var outlier := axis or distance > 3.76
	return {"applied": not outlier, "rejected_as_cq_checkpoint": false, "flagged_as_outlier": outlier,
		"mahalanobis_distance": distance, "reason_key": "CONTROL_OUTLIER_3SIGMA" if outlier else "CONTROL_APPLIED"}
