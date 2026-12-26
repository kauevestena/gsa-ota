extends RefCounted
## Detached fictional F16 reference. Does not perform transactions or authorize access.

const FLAGS := ["escort_active", "disguise_active", "disguise_broken", "offpeak_active",
	"community_authorization_active", "calm_protection_active"]

static func attention(input: Variant) -> Variant:
	if not input is Dictionary:
		return null
	for key: String in FLAGS:
		if not input.get(key) is bool:
			return null
	var suppressed: bool = input.calm_protection_active or input.community_authorization_active
	var multiplier := 1.0
	if input.escort_active:
		multiplier *= 0.5
	if input.disguise_active and not input.disguise_broken:
		multiplier *= 0.5
	if input.offpeak_active:
		multiplier *= 0.5
	return {"attention_gain_multiplier": 0.0 if suppressed else maxf(0.25, multiplier),
		"suppress_threats": suppressed}

static func _rank(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and value >= 0 and value <= 2147483647 and value == floor(float(value))

static func authorization(input: Variant) -> Variant:
	if not input is Dictionary or not input.get("counterpart_id") is String \
			or input.counterpart_id.strip_edges().is_empty():
		return null
	var ok := false
	var consulted := false
	var reason: String
	if input.counterpart_id != "associacao_bairro":
		reason = "authorization.error.bribery_not_allowed"
	elif not _rank(input.get("negotiation_rank")) or not _rank(input.get("required_hostility_rank")):
		return null
	elif input.negotiation_rank < input.required_hostility_rank:
		reason = "authorization.error.negotiation_skill_insufficient"
	elif not input.get("calm_protection_active") is bool:
		return null
	elif input.calm_protection_active:
		ok = true
		reason = "calm.zero_fee"
	else:
		if not input.get("prepared_service_succeeded") is bool:
			return null
		consulted = true
		ok = input.prepared_service_succeeded
		if ok:
			reason = "authorization.community_granted"
		elif not input.has("prepared_service_rejection_reason"):
			return null
		elif input.prepared_service_rejection_reason == null:
			reason = "ledger.error.insufficient_funds"
		elif input.prepared_service_rejection_reason is String:
			reason = input.prepared_service_rejection_reason
		else:
			return null
	return {"succeeded": ok, "community_authorization_granted": ok,
		"reason_key": reason, "service_consulted": consulted}
