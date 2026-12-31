extends RefCounted
## Detached original CalmPolicyCoordinator reference for prepared ASCII IDs.
## No live actor, scheduler, player settings, payment or quality effects.
var _city := false
var _contract := false
var _area: Variant = null
var _pending := {}
var _dogs: Dictionary = {}
var _order: Array[String] = []

static func _finite_nonnegative(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= 0.0

static func _id(value: Variant) -> bool:
	if not value is String or value.is_empty():
		return false
	for i in value.length():
		var c: int = value.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95 or c == 45):
			return false
	return true

func _protected() -> bool:
	return _city or _contract

func _clear_hazards() -> void:
	_pending.clear()
	for dog: Dictionary in _dogs.values():
		dog.active = false
		dog.suppressed_by_calm = true
		dog.end_reason = "hazard.dog.suppressed_by_calm"

func snapshot(result: Variant = null) -> Dictionary:
	var copies := []
	for id: String in _order:
		copies.append(_dogs[id].duplicate(true))
	return {"calm_city": _city, "calm_contract": _contract, "reserved_area_id": _area,
		"protection_active": _protected(), "indicator_key": "hud.calm_protection.active" if _protected() else "hud.calm_protection.inactive",
		"pending_count": _pending.size(), "dogs": copies, "result": result}

func apply(op: String, input: Variant) -> Variant:
	if not input is Dictionary:
		return null
	var result: Variant = null
	match op:
		"set_city":
			if not input.get("enabled") is bool:
				return null
			_city = input.enabled
			if _protected(): _clear_hazards()
		"set_contract":
			if not input.get("enabled") is bool or (input.enabled and input.get("reserved_area_id") != null and not _id(input.reserved_area_id)):
				return null
			_contract = input.enabled
			_area = input.get("reserved_area_id") if _contract else null
			if _protected(): _clear_hazards()
		"queue":
			if not _id(input.get("event_id")):
				return null
			result = not _protected() and not _pending.has(input.event_id)
			if result: _pending[input.event_id] = true
		"resolve":
			if _protected():
				_clear_hazards()
				result = []
			else:
				result = _pending.keys()
				result.sort()
				_pending.clear()
		"register_dog":
			if not _id(input.get("dog_id")) or _dogs.has(input.dog_id) or not _finite_nonnegative(input.get("distance_m")):
				return null
			var distance: float = input.distance_m
			var dog := {"dog_id": input.dog_id, "active": not _protected() and distance <= 30.0,
				"elapsed_s": 0.0, "distance_m": distance, "pacified_by_treat": false,
				"suppressed_by_calm": _protected(), "end_reason": null}
			if _protected(): dog.end_reason = "hazard.dog.suppressed_by_calm"
			elif distance > 30.0: dog.end_reason = "hazard.dog.out_of_range"
			_dogs[input.dog_id] = dog
			_order.append(input.dog_id)
			result = dog.duplicate(true)
		"step_dog":
			if not _id(input.get("dog_id")) or not _dogs.has(input.dog_id) or not _finite_nonnegative(input.get("dt_s")) or not _finite_nonnegative(input.get("distance_m")):
				return null
			var dog: Dictionary = _dogs[input.dog_id]
			if dog.active and not _finite_nonnegative(dog.elapsed_s + input.dt_s):
				return null
			dog.distance_m = input.distance_m
			if dog.active:
				dog.elapsed_s += input.dt_s
				if dog.distance_m > 40.0:
					dog.active = false; dog.end_reason = "hazard.dog.out_of_range"
				elif dog.elapsed_s >= 10.0:
					dog.active = false; dog.end_reason = "hazard.dog.timeout"
			result = dog.duplicate(true)
		_:
			return null
	return snapshot(result)

static func prepared_example() -> Dictionary:
	var s := new()
	s.apply("queue", {"event_id": "prepared_a"})
	var before: Dictionary = s.apply("queue", {"event_id": "prepared_z"})
	s.apply("register_dog", {"dog_id": "prepared_dog_1", "distance_m": 18.0})
	s.apply("step_dog", {"dog_id": "prepared_dog_1", "dt_s": 2.5, "distance_m": 25.0})
	var city: Dictionary = s.apply("set_city", {"enabled": true})
	s.apply("set_contract", {"enabled": true, "reserved_area_id": "prepared_area"})
	var held: Dictionary = s.apply("set_city", {"enabled": false})
	s.apply("set_contract", {"enabled": false})
	var released: Dictionary = s.apply("resolve", {})
	return {"pending_before": before.pending_count, "pending_protected": city.pending_count,
		"dog_elapsed_s": city.dogs[0].elapsed_s, "contract_still_protected": held.protection_active,
		"old_events_released": released.result.size()}
