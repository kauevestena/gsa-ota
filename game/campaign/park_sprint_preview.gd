extends Node3D
## A flat, closed Park Sprint rehearsal, separate from the campaign.
## Practice records are stored separately; no campaign or career data changes.

const Rider = preload("res://campaign/park_sprint_bicycle.gd")
const Art = preload("res://campaign/park_bicycle_visual.gd")
const GateRules = preload("res://campaign/park_sprint.gd")
const Records = preload("res://campaign/park_sprint_records.gd")
const ResultsIdlePanel = preload("res://campaign/static_reading_panel.gd")
const RESULTS_SETTLED_TICKS := 12
const HALF_GATE := 2.05
const MINT := Color("#74d8ba")
const YELLOW := Color("#f0bc6d")
const GATES := GateRules.GATES
var rider := Rider.new()
var _art := Art.new()
var _root := Node3D.new()
var _camera := Camera3D.new()
var _status := Label.new()
var _camera_yaw := 0.0
var _distance := 0.0
var _last_gate := -1
var _lights: Array[MeshInstance3D] = []
var _control := Vector3.ZERO
var _approach_ended := false
var _records := Records.new()
var _best_time := INF
var _result_recorded := false
var _result_label := ""
var _terminal_results := false
var _untimed_approach := true
var _results_still_ticks := 0
var _results_idle_panel: Node


func _ready() -> void:
	_best_time = _records.best("bicycle")
	_build_site()
	add_child(_root)
	_root.add_child(_art)
	add_child(_camera)
	_camera.current = true
	_camera.fov = 57.0
	var hud := CanvasLayer.new()
	add_child(hud)
	hud.add_child(_status)
	_status.position = Vector2(22, 18)
	_status.add_theme_font_size_override("font_size", 20)
	_status.add_theme_color_override("font_outline_color", Color("#191f1d"))
	_status.add_theme_constant_override("outline_size", 5)
	_sync_view(1.0, true)
	if OS.get_cmdline_user_args().has("--boot-park-sprint-smoke"):
		if rider.pose()[0] == Rider.GRID_EAST and rider.score().state == "ready" and _lights.size() == 5:
			print("GSA_OTA_PACKAGED_PARK_SPRINT_PASS")
			get_tree().quit()
		else:
			get_tree().quit(1)


func _physics_process(dt: float) -> void:
	var left := Input.is_physical_key_pressed(KEY_A)
	var right := Input.is_physical_key_pressed(KEY_D)
	var pedal := Input.is_physical_key_pressed(KEY_W)
	var reverse := Input.is_physical_key_pressed(KEY_S)
	var braking := Input.is_physical_key_pressed(KEY_SPACE)
	var steer := float(left) - float(right)
	var throttle := float(pedal) - float(reverse)
	var brake := float(braking)
	_control = Vector3(throttle, brake, steer)
	var p := rider.pose()
	# A stopped approach is the only non-result view that may go idle.
	# A rider stopped during a timed attempt must keep sampling.
	if _terminal_results or (_untimed_approach and not _approach_ended and p[3] == 0.0):
		var any_control := left or right or pedal or reverse or braking
		if _hold_settled_preview(p[2], dt, any_control):
			return
	if not _approach_ended:
		rider.tick(dt, throttle, brake, steer)
	var after := rider.pose()
	# Keep free riding on the untimed grid inside the authored ground.
	# During the sprint only the original swept scorer judges boundaries.
	if rider.score().state == "ready" and (after[0] < -14.0 or after[0] > 22.0 or absf(after[1]) > 16.0):
		_approach_ended = true
	_distance += Vector2(after[0] - p[0], after[1] - p[1]).length() * signf(after[3])
	_sync_view(dt, false)


func _hold_settled_preview(heading: float, dt: float, any_control: bool) -> bool:
	# A stopped view must not interrupt the existing camera ease.
	if any_control or _approach_yaw(heading, dt) != _camera_yaw:
		_restore_results_renderer()
		return false
	if _results_idle_panel == null:
		_results_still_ticks += 1
		if _results_still_ticks < RESULTS_SETTLED_TICKS:
			return false
		_results_idle_panel = ResultsIdlePanel.new()
		add_child(_results_idle_panel)
	return true


func _restore_results_renderer() -> void:
	_results_still_ticks = 0
	if _results_idle_panel == null:
		return
	var old := _results_idle_panel
	_results_idle_panel = null
	remove_child(old)
	old.queue_free()


func _approach_yaw(heading: float, dt: float) -> float:
	return lerp_angle(_camera_yaw, heading, 1.0 - exp(-dt * 4.6))


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode == KEY_R:
		_restore_results_renderer()
		rider = Rider.new()
		_approach_ended = false
		_result_recorded = false
		_result_label = ""
		_control = Vector3.ZERO
		_distance = 0.0
		_sync_view(1.0, true)
	elif event.physical_keycode == KEY_ESCAPE:
		_restore_results_renderer()
		get_tree().change_scene_to_file("res://Title.tscn")


func _sync_view(dt: float, snap: bool) -> void:
	var p := rider.pose()
	_root.position = Vector3(p[0], 0.025, -p[1])
	_root.rotation.y = p[2] - PI / 2.0
	_art.pose(_distance, _control.z, -rider.bank())
	_camera_yaw = p[2] if snap else _approach_yaw(p[2], dt)
	var forward := Vector3(cos(_camera_yaw), 0.0, -sin(_camera_yaw))
	_camera.position = _root.position - forward * 5.1 + Vector3.UP * 2.65 \
		+ Vector3(-forward.z, 0.0, forward.x) * 0.91
	_camera.look_at(_root.position + forward * 3.3 + Vector3.UP * 0.79)
	var report := rider.score()
	_untimed_approach = report.state == "ready"
	_terminal_results = not _untimed_approach and report.state != "riding"
	if report.state == "finished" and not _result_recorded:
		_result_recorded = true
		var record := _records.submit("bicycle", report)
		_best_time = record.best
		if record.improved:
			_result_label = " · New personal best" if record.saved else " · Session best (not saved)"
	if report.gate != _last_gate:
		for i in _lights.size():
			_lights[i].visible = i == report.gate
		_last_gate = report.gate
	var samples: float = 100.0 * float(report.stable) / report.samples if report.samples > 0 else 100.0
	var status: String = {"ready": "Ride through START to begin",
		"riding": "Next gate %s" % report.gate,
		"finished": "Finished · %s" % report.medal.capitalize(),
		"unsteady": "Head not level often enough",
		"missed_gate": "Missed a gate", "left_course": "Left the course"}.get(report.state, report.state)
	if report.state == "missed_gate":
		var miss := rider.missed_gate()
		if not miss.is_empty():
			var label := "Finish" if miss.index == GATES.size() - 1 else "Gate %d" % miss.index
			var outside := absf(miss.offset) - float(miss.half_width)
			var amount := "<0.01" if outside < 0.01 else "%.2f" % outside
			var side := "north" if miss.offset > 0.0 else "south"
			status = "%s: %s m beyond %s edge (±%.2f m)" % [label, amount, side, miss.half_width]
	if _approach_ended:
		status = "Left the approach · press R to retry"
	var personal_best := "%.2f s" % _best_time if is_finite(_best_time) else "none yet"
	_status.text = "Gimbalina’s Park Sprint · Closed-course preview\n%s · %.2f s · %.1f%% steady%s\nBicycle best: %s\nW/S Pedal / reverse · A/D Steer · Space Brake · R Retry · Esc Title" % [
		status, report.seconds, samples, _result_label, personal_best]


func _build_site() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#a3aba1")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#d1ddce")
	world.environment.ambient_light_energy = 0.45
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-37, -29, 0)
	sun.shadow_enabled = true
	sun.light_energy = 0.90
	add_child(sun)
	var park := _art._paint(Color("#687866"))
	var promenade := _art._paint(Color("#776e60"))
	var lane := _art._paint(Color("#466563"))
	var white := _art._paint(Color("#e7ddbd"))
	var ink := _art._paint(Color("#263637"))
	var mint := _art._paint(MINT)
	var gold := _art._paint(YELLOW)
	_art._box(self, Vector3(263,0.25,77), Vector3(100,-0.154,2), park)
	_art._box(self, Vector3(235,0.08,27), Vector3(100,-0.052,0), promenade)
	# Guide paint is flat and does not determine the gate crossing.
	for i in range(1, GATES.size()):
		var a := Vector3(GATES[i - 1][0], 0, -GATES[i - 1][1])
		var b := Vector3(GATES[i][0], 0, -GATES[i][1])
		var path := (b - a).normalized()
		var span := a.distance_to(b)
		var yaw := atan2(-path.z, path.x)
		var cross := Vector3(-path.z, 0, path.x)
		var center := (a + b) * 0.5
		_strip(Vector3(span,0.008,4.8), center, yaw, lane)
		var dashes: Array[Transform3D] = []
		for side: float in [-1,1]:
			_strip(Vector3(span,0.008,0.085), center + cross * 2.31 * side + Vector3.UP * 0.011, yaw, mint)
			for dash in range(6, int(span) - 2, 8):
				var at := a + path * dash + cross * 0.20 * side + Vector3.UP * 0.012
				dashes.append(Transform3D(Basis(Vector3.UP, yaw + 0.49 * side), at))
		_static_box_batch(Vector3(0.78,0.008,0.10), dashes, white)
	for i in GATES.size():
		var center := Vector3(GATES[i][0],0,-GATES[i][1])
		var end := i == 0 or i == GATES.size() - 1
		var height := 4.1 if end else 2.8
		var accent := gold if end else mint
		for side: float in [-1,1]:
			var base := center + Vector3.BACK * ((HALF_GATE + 0.18) * side)
			_art._box(self, Vector3(0.19,height,0.22), base + Vector3.UP * height * 0.5, ink)
			_art._box(self, Vector3(0.22,0.66,0.25), base + Vector3.UP * (height - 0.40), accent)
		if end:
			_art._box(self, Vector3(0.32,0.59,4.79), center + Vector3.UP * (height - 0.30), ink)
		for j in 10:
			var q := center + Vector3(0,0.019,-HALF_GATE + (j + 0.5) * HALF_GATE / 5.0)
			_art._box(self, Vector3(0.42,0.012,HALF_GATE / 5.0), q, white if j % 2 == 0 else ink)
		var nameplate := Label3D.new()
		nameplate.font_size = 54
		nameplate.modulate = Color("#fff1d9")
		nameplate.pixel_size = 0.014
		nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		nameplate.text = "START" if i == 0 else ("FINISH" if end else str(i))
		nameplate.position = center + Vector3.UP * (height - 0.15 if end else height + 0.20)
		add_child(nameplate)
		_lights.append(_art._box(self, Vector3(0.14,0.08,4.10), center + Vector3.UP * 0.055, accent))
	# Original roadside stalls sit south of the timed corridor; the
	# landmarks do not act as triggers or change the swept gates.
	var wood := _art._paint(Color("#966f54"))
	var names := ["CALDO DE CANA", "CAFÉ DO PARQUE", "OFICINA PEDAL"]
	var awnings := [Color("#499483"), Color("#b25e49"), Color("#4d7497")]
	var positions := [22.0, 102.0, 161.0]
	for j in 3:
		_market_stall(Vector3(positions[j],0,15), names[j], awnings[j], wood, ink, white)
		for k: float in [-1,1]:
			_tree(Vector3(positions[j] + k * 7.0,0,18.1), 1.12 if k < 0 else 0.93)
	for j in 16:
		_tree(Vector3(-13.0 + 14.5 * j,0,-16.8 - 1.3 * (j % 3)), 0.84 + 0.12 * (j % 4))
	# Low stone margins separate the gathering place from the green.
	var masonry := _art._paint(Color("#939584"))
	for z: float in [-14.3, 19.7]:
		_art._box(self, Vector3(232,0.20,0.33), Vector3(100,0.092,z), masonry)


func _market_stall(at: Vector3, title: String, color: Color, wood: Material, ink: Material, canvas: Material) -> void:
	var cloth := _art._paint(color)
	_art._box(self, Vector3(5.6,1.08,3.2), at + Vector3(0,0.55,0), cloth)
	_art._box(self, Vector3(5.82,0.14,0.55), at + Vector3(0,1.13,-1.55), wood)
	_art._box(self, Vector3(5.6,1.58,0.16), at + Vector3(0,1.78,1.53), cloth)
	for x: float in [-2.63,2.63]:
		_art._box(self, Vector3(0.14,1.63,0.14), at + Vector3(x,1.82,-1.40), ink)
	# Preserve the original fabric strips and individual colors. Keep each
	# awning local to its stall so the rest of the course can still cull it.
	for band in 2:
		var roofs: Array[Transform3D] = []
		var hems: Array[Transform3D] = []
		var palette := cloth if band == 0 else canvas
		var tilt := Basis(Vector3.RIGHT, -0.10)
		for stripe in range(band, 9, 2):
			var offset := 0.64 * (stripe - 4)
			roofs.append(Transform3D(tilt, at + Vector3(offset,2.64,-0.39)))
			hems.append(Transform3D(Basis.IDENTITY, at + Vector3(offset,2.31,-2.43)))
		_static_box_batch(Vector3(0.64,0.12,4.17), roofs, palette)
		_static_box_batch(Vector3(0.64,0.29,0.06), hems, palette)
	_art._box(self, Vector3(5.00,0.57,0.14), at + Vector3(0,2.94,-0.55), ink)
	var label := Label3D.new()
	label.text = title
	label.font_size = 41
	label.pixel_size = 0.011
	label.modulate = Color("#f7e9c9")
	label.rotation.y = PI
	label.position = at + Vector3(0,2.93,-0.63)
	add_child(label)


func _tree(at: Vector3, scale: float) -> void:
	var trunk := _art._paint(Color("#615247"))
	var leaf_a := _art._paint(Color("#596d51"))
	var leaf_b := _art._paint(Color("#6d805a"))
	_art._tube(self, at, at + Vector3(0.12,3.3,0.08) * scale, 0.134 * scale, trunk)
	_art._round(self, at + Vector3(0.10,3.40,0.02) * scale,
		Vector3(1.72,1.27,1.48) * scale, leaf_a)
	_art._round(self, at + Vector3(-0.58,3.85,-0.22) * scale,
		Vector3(1.24,0.98,1.23) * scale, leaf_b)
	_art._round(self, at + Vector3(0.94,3.62,0.18) * scale,
		Vector3(1.14,0.90,1.11) * scale, leaf_a)


func _strip(size: Vector3, at: Vector3, yaw: float, color: Material) -> void:
	var strip := _art._box(self, size, at, color)
	strip.rotation.y = yaw


func _static_box_batch(size: Vector3, transforms: Array[Transform3D], color: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i, transforms[i])
	var marks := MultiMeshInstance3D.new()
	marks.multimesh = batch
	marks.material_override = color
	add_child(marks)
