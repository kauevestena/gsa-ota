extends RefCounted
## Detached composition of original F16 rules with the existing score tracker.
const F16 = preload("res://science/original_f16_countermeasures.gd")
const Score = preload("res://science/original_territory_score.gd")
var _tracker := Score.new()

func configure(zones: Variant) -> bool:
	return _tracker.configure(zones)

func snapshot() -> Array[Dictionary]:
	return _tracker.snapshot()

func advance(input: Variant) -> Variant:
	if not input is Dictionary or not input.get("zone") is String or input.zone.strip_edges().is_empty():
		return null
	var effective: Variant = F16.attention(input.get("countermeasures"))
	if effective == null:
		return null
	var state: Variant = _tracker.advance({"zone": input.zone, "dt_s": input.get("dt_s"),
		"active_capture": input.get("active_capture"), "gain_multiplier": effective.attention_gain_multiplier,
		"suppressed": effective.suppress_threats})
	if state == null:
		return null
	var level := 0
	for row: Dictionary in state:
		if row.zone_id == input.zone:
			level = clampi(floori(float(row.score) / 20.0), 0, 5)
			break
	return {"gain_multiplier": effective.attention_gain_multiplier, "suppressed": effective.suppress_threats,
		"displayed_level": level, "zones": state}
