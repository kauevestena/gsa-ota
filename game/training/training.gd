extends Node3D
## The survey cart runs on a flat original practice yard. The camera is fixed
## north, with an explicitly ideal mount pose; there is no navigation filter yet.

const Job := preload("res://training/facade_job.gd")
const KEYS := {"west": KEY_A, "east": KEY_D, "south": KEY_S, "north": KEY_W,
	"capture": KEY_SPACE, "process": KEY_Q, "deliver": KEY_ENTER, "menu": KEY_ESCAPE}
const SPEED := 3.0
const PRACTICE_IDLE_FPS := 100
const PRACTICE_IDLE_SETTLE := 0.36

var _profile := "ordinary"
var _job := Job.new()
var _camera: Camera3D
var _east := -3.0
var _north := 10.0
var _hud: Dictionary = {}
var _may_idle := false
var _idle_override := false
var _saved_fps := 0
var _idle_wait := PRACTICE_IDLE_SETTLE


func _ready() -> void:
	for key in KEYS:
		var action := StringName("survey_" + key)
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var event := InputEventKey.new()
			event.physical_keycode = KEYS[key]
			InputMap.action_add_event(action, event)
	if get_tree().get_meta("survey_profile", "ordinary") == "calm":
		_profile = "calm"
	var stored := _job.open("user://depot-%s.json" % _profile)
	_build_yard()
	_build_hud()
	_sync_camera()
	var message := "Contract accepted. Capture from each orange pad, then from the blue overview pad."
	if stored.blocked:
		message = "This slot could not be read. Its data were preserved; capture and delivery are disabled."
	elif stored.resumed:
		message = "Survey restored. Your cart is back at the start of the near line."
	_refresh(message)
	# The yard is static between inputs. Do not alter command-line
	# regression clocks, recording, or an existing player override.
	var args := OS.get_cmdline_args()
	_may_idle = (DisplayServer.get_name() != "headless" and Engine.get_write_movie_path().is_empty()
		and "--script" not in args and "-s" not in args and not OS.low_processor_usage_mode
		and (Engine.max_fps == 0 or Engine.max_fps > PRACTICE_IDLE_FPS))


func _set_idle(idle: bool) -> void:
	if idle:
		if not _may_idle or _idle_override or OS.low_processor_usage_mode:
			return
		if Engine.max_fps > 0 and Engine.max_fps <= PRACTICE_IDLE_FPS:
			return
		_saved_fps = Engine.max_fps
		_idle_override = true
		Engine.max_fps = PRACTICE_IDLE_FPS
	elif _idle_override:
		_idle_override = false
		Engine.max_fps = _saved_fps


func _exit_tree() -> void:
	_set_idle(false)


func _input(event: InputEvent) -> void:
	# Resume normal drawing on receipt of a practice key, not one physics
	# tick later. Let that input's camera or HUD update reach the window.
	if not _may_idle or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode in KEYS.values():
		_idle_wait = PRACTICE_IDLE_SETTLE
		_set_idle(false)


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("survey_menu"):
		_set_idle(false)
		get_tree().change_scene_to_file("res://Title.tscn")
		return
	var input := Input.get_vector("survey_west", "survey_east", "survey_south", "survey_north")
	if input == Vector2.ZERO:
		_idle_wait = maxf(_idle_wait - delta, 0.0)
		_set_idle(_idle_wait == 0.0)
	else:
		_idle_wait = PRACTICE_IDLE_SETTLE
		_set_idle(false)
	var previous_east := _east
	var previous_north := _north
	var previous := Vector2(_east, _north)
	_east = clampf(_east + input.x * SPEED * delta, -8.0, 8.0)
	_north = clampf(_north + input.y * SPEED * delta, -5.0, 10.0)
	if _east != previous_east or _north != previous_north:
		_sync_camera()
	if Input.is_action_just_pressed("survey_capture"):
		_refresh(_job.capture([_east, _north, 1.15],
			[(_east - previous.x) / delta, (_north - previous.y) / delta, 0.0]))
	elif Input.is_action_just_pressed("survey_process"):
		_refresh("Reprocessed the committed observations.")
	elif Input.is_action_just_pressed("survey_deliver"):
		_refresh(_job.deliver())


func _refresh(message: String) -> void:
	var state := _job.inspect()
	var product: Dictionary = state.product
	var report: Dictionary = state.report
	var quality: String = {
		"missing_features": "Need distinct viewpoints (at least 1 m apart).",
		"coverage_limit": "Coverage incomplete. Roll back to the blue overview line.",
		"approved": "Ready to deliver.",
		"rmse_limit": "Independent check error is too large.",
		"quality_limit": "Too few qualified image observations.",
	}.get(report.qc, "QC unavailable.")
	var rmse := "not available" if report.rmse_m == null else "%.3f m" % report.rmse_m
	_hud.Status.text = message
	_hud.Coverage.text = "%d/12 m² covered  ·  %d/3 features" % [product.area_m2, product.points.size()]
	_hud.QC.text = "%s\nIndependent RMSE: %s" % [quality, rmse]
	_hud.Wallet.text = "Ledger: %d Coords" % state.ledger
	for i in range(Job.Contract.FEATURES.size()):
		var feature: String = Job.Contract.FEATURES[i]
		var known: Array = product.cell_ids[feature]
		var squares := PackedStringArray()
		for cell in [3, 4, 1, 2]:
			squares.append("■" if cell in known else "□")
		_hud["Panel" + str(i)].text = "%s  %s %s / %s %s" % ["ABC"[i], squares[0], squares[1], squares[2], squares[3]]
	if state.settled:
		_hud.QC.text = "Delivered  ·  Independent RMSE: " + rmse


func _sync_camera() -> void:
	_camera.position = Vector3(_east, 1.15, -_north)
	_hud.Position.text = "Cart: east %+.1f m, north %+.1f m" % [_east, _north]


func _build_yard() -> void:
	_box(Vector3(0, -0.2, -4), Vector3(22, 0.4, 22), Color("#26353c"))
	_box(Vector3(0, 1.5, -12.24), Vector3(12, 3, 0.25), Color("#53605e"))
	for i in range(Job.Contract.FEATURES.size()):
		var location: Array = Job.SCENE[Job.Contract.FEATURES[i]]
		var enu := Vector3(location[0], location[2], -location[1])
		var ink := [Color("#4ea18b"), Color("#d18e5b"), Color("#527fab")][i] as Color
		_box(enu, Vector3(2.0, 2.0, 0.08), ink)
		_box(enu + Vector3(0, 0, 0.052), Vector3(0.015, 2.0, 0.015), Color("#f2efe4"))
		_box(enu + Vector3(0, 0, 0.052), Vector3(2.0, 0.015, 0.015), Color("#f2efe4"))
		_sign("ABC"[i], enu + Vector3(0, 0.74, 0.08), 48)
	_box(Vector3(0, 0.008, -10), Vector3(11, 0.015, 0.07), Color("#df9d5c"))
	_box(Vector3(0, 0.008, 0), Vector3(11, 0.015, 0.10), Color("#72acd4"))
	_sign("NEAR PASS", Vector3(-5.3, 0.45, -10.3), 22)
	_sign("OVERVIEW", Vector3(-5.3, 0.45, -0.2), 22)
	for pad in [-3.0, -1.5, 0.0, 1.5, 3.0]:
		_box(Vector3(pad, 0.012, -10), Vector3(0.36, 0.015, 0.36), Color("#efac66"))
	_box(Vector3(0, 0.012, 0), Vector3(0.50, 0.015, 0.50), Color("#a8d8f4"))
	for metre in range(-6, 7):
		_box(Vector3(metre, 0.009, -5), Vector3(0.025, 0.01, 10), Color("#394a51"))
	_camera = Camera3D.new()
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.fov = rad_to_deg(2 * atan(120.0 / 160.0))
	add_child(_camera)
	_camera.make_current()


func _box(position: Vector3, size: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = color
	mesh.material_override = paint
	mesh.position = position
	add_child(mesh)


func _sign(value: String, where: Vector3, size: int) -> void:
	var sign_node := Label3D.new()
	sign_node.text = value
	sign_node.font_size = size
	sign_node.outline_size = 5
	sign_node.position = where
	add_child(sign_node)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := ReferenceRect.new()
	frame.editor_only = false
	frame.border_color = Color(0.72, 0.88, 0.85, 0.55)
	frame.border_width = 1.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	var resize := func() -> void:
		var width := minf(root.size.x, root.size.y * 4.0 / 3.0)
		frame.position = Vector2((root.size.x - width) * 0.5, 1)
		frame.size = Vector2(width, root.size.y - 2)
	root.resized.connect(resize)
	resize.call()
	var card := PanelContainer.new()
	card.position = Vector2(14, 14)
	card.custom_minimum_size.x = 310
	root.add_child(card)
	var list := VBoxContainer.new()
	card.add_child(list)
	_label(list, "Title", "DEPOT SURVEY  /  " + _profile.to_upper(), 20)
	_label(list, "Position", "", 14)
	_label(list, "Coverage", "", 16)
	for i in range(3):
		_label(list, "Panel" + str(i), "", 16)
	_label(list, "QC", "", 14)
	_label(list, "Wallet", "", 15)
	_label(list, "Status", "", 14)
	var keys := Label.new()
	keys.text = "WASD  Roll cart  ·  SPACE  Capture  ·  Q  QC  ·  ENTER  Deliver  ·  ESC  Menu"
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	keys.add_theme_font_size_override("font_size", 16)
	keys.add_theme_constant_override("outline_size", 6)
	root.add_child(keys)
	keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	keys.offset_top = -33
	keys.offset_bottom = -9
	var aim := Label.new()
	aim.text = "+"
	aim.add_theme_font_size_override("font_size", 24)
	aim.add_theme_constant_override("outline_size", 4)
	aim.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aim.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(aim)
	aim.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	aim.position -= aim.size * 0.5


func _label(parent: VBoxContainer, key: String, value: String, size: int) -> void:
	var label := Label.new()
	label.name = key
	label.text = value
	label.custom_minimum_size.x = 310
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
	_hud[key] = label
