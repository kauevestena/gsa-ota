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
