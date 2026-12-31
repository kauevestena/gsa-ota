extends RefCounted
## Prepared road graph only. No scheduler, map edits, visit checks, or rewards.

const CASES = preload("res://campaign/city_detour_cases.json")
const CAP_SECONDS := 120.0
const WARNING_REFERENCE_SECONDS := 15


static func candidate(graph: Dictionary, row: Dictionary) -> Dictionary:
	var closed := {}
	for segment in row.active_closures + row.proposed_closures:
		closed[segment] = true
	var entry: String = row.entry
	var destination: String = row.destination
	var seconds := float(row.requested_duration_s)
	if not graph.has(entry) or not graph.has(destination) or closed.has(entry) or closed.has(destination) \
			or seconds <= 0.0 or not is_finite(seconds):
		return {}
	var visited := {}
	visited[entry] = true
	var queue: Array[Array] = [[entry]]
	var i := 0
	while i < queue.size():
		var route: Array = queue[i]
		i += 1
		var segment_id: String = route.back()
		if segment_id == destination:
			return {"route": route, "duration_s": minf(seconds, CAP_SECONDS),
				"warning_lead_s": WARNING_REFERENCE_SECONDS}
		for next_id in graph[segment_id]:
			if not closed.has(next_id) and not visited.has(next_id):
				visited[next_id] = true
				queue.append(route + [next_id])
	return {}


static func after(events: Array, elapsed: float) -> Dictionary:
	var active: Array = []
	var closed := {}
	for event: Dictionary in events:
		if elapsed < float(event.duration_s):
			active.append(event.id)
			for segment in event.closed:
				closed[segment] = true
	var closures := closed.keys()
	closures.sort()
	return {"active": active, "closures": closures}


static func protection(contract: bool, city: bool, elapsed: float) -> Dictionary:
	var calm := contract or city
	return {"spectacle_only": calm, "threat": not calm, "hostile_stress": not calm, "elapsed_s": elapsed}


const LIFECYCLE = preload("res://science/original_city_event_lifecycle.json")
const EVENT_KINDS := ["trio-eletrico", "street-marathon", "pigeon-flock"]


class Lifecycle:
	var _city := false
	var _events := {}
	var _order: Array[String] = []
	var _graph: Dictionary
	var _candidate: Callable

	func _init(graph: Dictionary, route_candidate: Callable) -> void:
		_graph = graph
		_candidate = route_candidate

	func snapshot() -> Dictionary:
		var active: Array[String] = []
		var blocked := {}
		var records: Array = []
		for id in _order:
			var e: Dictionary = _events[id]
			records.append([id,e.active,e.elapsed,e.duration,e.spectacle,e.threat,e.stress,e.clutter,e.reason])
			if e.active:
				active.append(id)
				for segment in e.closed:
					blocked[segment] = true
		var closures := blocked.keys()
		closures.sort()
		return {"city":_city,"active":active,"closures":closures,"records":records}

	func apply(op: String, input: Dictionary) -> Dictionary:
		var reply: Variant = null
		if op == "start":
			var id: Variant = input.get("id")
			var kind: Variant = input.get("kind")
			var duration: Variant = input.get("duration_s")
			var calm: Variant = input.get("calm_contract")
			var raw_closed: Variant = input.get("closed")
			if not id is String or id.is_empty() or _events.has(id) or not kind is String or kind not in EVENT_KINDS \
					or not (duration is float or duration is int) or not is_finite(float(duration)) or duration <= 0 \
					or not calm is bool or not raw_closed is Array:
				return {}
			var ascii := RegEx.new()
			ascii.compile("^[a-zA-Z0-9_-]+$")
			if ascii.search(id) == null:
				return {}
			var graph: Dictionary = _graph
			var closed: Array = []
			for segment in raw_closed:
				if not segment is String or not graph.has(segment):
					return {}
				closed.append(segment)
			var route: Dictionary = _candidate.call(graph, {"entry":"seg_entry","destination":"seg_loop_back",
				"active_closures":snapshot().closures,"proposed_closures":closed,"requested_duration_s":duration})
			if route.is_empty():
				reply = "event.rejected.seals_unique_contract_route"
			else:
				var protected: bool = calm or _city
				_events[id] = {"active":true,"elapsed":0.0,"duration":route.duration_s,
					"spectacle":protected,"threat":not protected,"stress":not protected,
					"clutter":0.035 if kind == "pigeon-flock" else 0.0,"reason":null,"closed":closed}
				_order.append(id)
				reply = "event.started"
		elif op == "set_city":
			if not input.get("enabled") is bool:
				return {}
			_city = input.enabled
			if _city:
				for event: Dictionary in _events.values():
					if event.active:
						event.spectacle = true
						event.threat = false
						event.stress = false
		elif op == "step":
			var dt: Variant = input.get("dt_s")
			if not (dt is float or dt is int) or not is_finite(float(dt)) or dt < 0:
				return {}
			for event: Dictionary in _events.values():
				if not event.active:
					continue
				if dt >= event.duration - event.elapsed:
					event.active = false
					event.elapsed = event.duration
					event.threat = false
					event.stress = false
					event.reason = "event.ended.duration_completed"
				else:
					event.elapsed += dt
		else:
			return {}
		var out := snapshot()
		out["result"] = reply
		return out


static func new_lifecycle() -> Lifecycle:
	return Lifecycle.new(CASES.data.directed_segments, candidate)


static func lifecycle_example() -> Dictionary:
	var ex := new_lifecycle()
	ex.apply("start", {"id":"pigeons","kind":"pigeon-flock","closed":["seg_main"],"duration_s":180,"calm_contract":false})
	ex.apply("step", {"dt_s":21})
	ex.apply("set_city", {"enabled":true})
	var calm := ex.apply("set_city", {"enabled":false})
	if calm.is_empty() or not calm.records[0][1] or not calm.records[0][4] or calm.records[0][5] or calm.records[0][6]:
		return {}
	var end := ex.apply("step", {"dt_s":99})
	if end.is_empty() or end.records[0][1] or not end.closures.is_empty():
		return {}
	return {"calm_s":calm.records[0][2],"clutter":calm.records[0][7],"end_s":end.records[0][2]}
