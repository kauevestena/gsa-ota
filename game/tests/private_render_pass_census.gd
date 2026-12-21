extends RefCounted
## Diagnostics only. Record the ordinary frame with all geometry, shadows, HUD
## and input paths intact. Zero engine counters are reported as unsupported.
var phase := "title"
var _viewport: RID
var _last := 0
var _phases: Dictionary = {}


func attach(tree: SceneTree) -> void:
	_viewport = tree.root.get_viewport_rid()
	if DisplayServer.get_name() != "headless":
		RenderingServer.viewport_set_measure_render_time(_viewport, true)
	RenderingServer.frame_post_draw.connect(_draw)
	print("GSA_PRIVATE_RENDER_BACKEND ", JSON.stringify({
		"method": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(), "gpu": RenderingServer.get_video_adapter_name(),
		"size": str(tree.root.size), "content_size": str(tree.root.content_scale_size), "display": DisplayServer.get_name(),
		"engine": Engine.get_version_info()["string"]}))


func _draw() -> void:
	var now := Time.get_ticks_usec()
	if not _phases.has(phase):
		_phases[phase] = [PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array(),
			PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array()]
	var values: Array = _phases[phase]
	if _last > 0:
		values[0].append((now - _last) / 1000.0)
	values[1].append(RenderingServer.viewport_get_measured_render_time_cpu(_viewport))
	values[2].append(RenderingServer.viewport_get_measured_render_time_gpu(_viewport))
	values[3].append(RenderingServer.get_frame_setup_time_cpu())
	var draws := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	values[4].append(RenderingServer.viewport_get_render_info(_viewport, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, draws))
	values[5].append(RenderingServer.viewport_get_render_info(_viewport, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, draws))
	values[6].append(RenderingServer.viewport_get_render_info(_viewport, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS, draws))
	values[7].append(RenderingServer.viewport_get_render_info(_viewport,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	_last = now


func detach() -> void:
	if RenderingServer.frame_post_draw.is_connected(_draw):
		RenderingServer.frame_post_draw.disconnect(_draw)
	if DisplayServer.get_name() != "headless":
		RenderingServer.viewport_set_measure_render_time(_viewport, false)


func publish() -> void:
	for name: String in _phases:
		var values: Array = _phases[name]
		var keys := ["interframe_ms","viewport_cpu_ms","viewport_gpu_ms","setup_cpu_ms","scene_draws","shadow_draws","canvas_draws","scene_primitives"]
		var row := {"phase":name}
		for slot in keys.size():
			var values_i: PackedFloat64Array = values[slot]
			values_i.sort()
			var n := values_i.size()
			var nonzero := n - values_i.bsearch(0.0, false)
			row[keys[slot]] = {"n":n,"nonzero":nonzero,
				"p50":values_i[int((n - 1) * 0.50)] if n else 0.0,
				"p95":values_i[int((n - 1) * 0.95)] if n else 0.0,
				"max":values_i[n - 1] if n else 0.0}
		print("GSA_PRIVATE_RENDER_PASS_CENSUS ", JSON.stringify(row))
