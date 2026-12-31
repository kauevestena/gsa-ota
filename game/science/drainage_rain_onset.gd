extends RefCounted
## Original HIST-02 rain trigger, isolated from the engine's weather and save APIs.
## Calendar inputs are continuous game seconds; never subtract wrapped clock labels.
## Source: original CityContractDelivery.cs at bb4b6fc15fde66c893e6b1059a47b3425388e0f4.
## Callers supply the accepted job state and its expiry. This does not enforce expiry.

const DELAY_GAME_SECONDS := 3 * 3600.0


static func starts_rain(sample: Dictionary) -> bool:
	if sample.get("mission") != "HIST-02" or not sample.get("active") is bool \
			or not sample.get("active") or not sample.get("already_raining") is bool \
			or sample.get("already_raining"):
		return false
	var accepted: Variant = sample.get("accepted_game_seconds")
	var now: Variant = sample.get("current_game_seconds")
	var expiry: Variant = sample.get("expiry_game_seconds")
	if not _calendar_number(accepted) or not _calendar_number(now) or not _calendar_number(expiry):
		return false
	if accepted < 0.0 or now < accepted or expiry < accepted:
		return false
	# Exposure count deliberately has no bearing on starting the rain.
	return now >= float(accepted) + DELAY_GAME_SECONDS and now <= expiry


static func _calendar_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
