extends RefCounted
## Original prepared inputs only; no live campaign, inventory or camera effect.

const MAX_STRESS := 100.0
const REST_RATE := 5.0
const CORN_POINTS := 30.0
const COOLDOWN := 10.0
const ESCAPE_HOLD := 5.0
const EPSILON := 1.0e-9
const STARTLE := {"horn": 10.0, "pothole": 15.0, "dog": 20.0, "fireworks": 25.0}


static func restore(state: Dictionary) -> Dictionary:
	var stress: Variant = state.get("stress")
	var cooldown: Variant = state.get("cooldown_s")
	var hold: Variant = state.get("max_hold_s")
	var count: Variant = state.get("retreat_count")
	var fled: Variant = state.get("fled")
	if not _finite(stress) or stress < 0.0 or stress > MAX_STRESS \
			or not _finite(cooldown) or cooldown < 0.0 or cooldown > COOLDOWN \
			or not _finite(hold) or hold < 0.0 or not _finite(count) or count < 0.0 \
			or floorf(float(count)) != count or not fled is bool or state.get("injured") != false:
		return {}
	if fled and (stress < MAX_STRESS or hold < ESCAPE_HOLD - EPSILON or count < 1):
		return {}
	return {"stress": float(stress), "cooldown_s": float(cooldown), "max_hold_s": float(hold),
		"retreat_count": int(count), "fled": fled, "injured": false}


static func step(state: Dictionary, event: Dictionary) -> Dictionary:
	var next := restore(state)
	if next.is_empty():
		return {}
	match event.get("op"):
		"startle":
			var kind: Variant = event.get("kind")
			if not STARTLE.has(kind):
				return {}
			if not next.fled:
				next.stress = minf(MAX_STRESS, next.stress + STARTLE[kind])
		"corn":
			next.fed = not next.fled and next.cooldown_s == 0.0
			if next.fed:
				next.stress = maxf(0.0, next.stress - CORN_POINTS)
				next.max_hold_s = 0.0
				next.cooldown_s = COOLDOWN
		"tick":
			var elapsed: Variant = event.get("elapsed_s")
			var resting: Variant = event.get("resting")
			if not _finite(elapsed) or elapsed <= 0.0 or not resting is bool:
				return {}
			next.cooldown_s = maxf(0.0, next.cooldown_s - elapsed)
			if not next.fled:
				if resting:
					next.stress = maxf(0.0, next.stress - REST_RATE * elapsed)
				if next.stress >= MAX_STRESS - EPSILON:
					next.max_hold_s += elapsed
					if next.max_hold_s >= ESCAPE_HOLD - EPSILON:
						next.fled = true
						next.retreat_count += 1
				else:
					next.max_hold_s = 0.0
		"office":
			next.stress = 0.0
			next.cooldown_s = 0.0
			next.max_hold_s = 0.0
			next.fled = false
		_:
			return {}
	return next


static func _finite(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
