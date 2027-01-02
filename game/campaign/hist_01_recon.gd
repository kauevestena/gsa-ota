extends Node3D
## Reconnaissance on the original line of frontages. A visit is not a camera
## observation. Protecting raw evidence is explicit; this scene never loads a
## campaign/practice service or evaluates a survey product.

const Frame := preload("res://science/map_frame.gd")
const Route := preload("res://campaign/hist_01_frontages.gd")
const RawImage := preload("res://campaign/hist_01_raw_image.gd")
const CaptureRoll := preload("res://campaign/hist_01_capture_roll.gd")
const EvidenceStore := preload("res://campaign/hist_01_evidence_store.gd")
const PhotoSupport := preload("res://campaign/hist_01_photo_support.gd")
const ScoutMap := preload("res://campaign/hist_01_scout_map.gd")
const ScoutGimbalina := preload("res://campaign/hist_01_scout_gimbalina.gd")
const SpotterHazard := preload("res://campaign/hist_01_spotter_hazard.gd")
const FlyerShader := preload("res://campaign/hist_01_flyer.gdshader")
const PigeonShader := preload("res://campaign/pigeon_lens.gdshader")
const MudShader := preload("res://campaign/mud_lens.gdshader")
const RECON_DISPLAY_LAYER := 2
const CART_SPEED := 4.0
const WORLD_IDLE_DELAY_S := 0.25
# Keep both cart wheels inside the authored asphalt (south edge at 8.7 m).
const MAX_SETBACK_M := 6.0
const INSPECTION_WINDOW_M := 1.6
const UPPER_PITCH_DEG := 26.0
const YAW_STEP_DEG := 15.0
# Original tutorial-block office entrance and the city's horizontal curb approach.
const OFFICE_ENTRY := ["office_entry", 500232.0, 7400005.0, 101.5]
const OFFICE_APPROACH := ["office_approach", 500232.0, 7400003.5, 100.0]
const OFFICE_RADIUS_M := 5.5


@onready var _cart: Node3D = $Cart
@onready var _camera: Camera3D = $Camera
@onready var _register: Label = $HUD/Register
@onready var _waypoint: Label = $HUD/Waypoint
@onready var _status: Label = $HUD/Status
@onready var _photo_pair: ColorRect = $HUD/PhotoPair
@onready var _photo_preview: ColorRect = $HUD/PhotoPreview
@onready var _roll_summary: ColorRect = $HUD/RollSummary
@onready var _custody_view: ColorRect = $HUD/CustodyView
@onready var _commission: ColorRect = $HUD/Commission
var _sites: Array[Vector3] = []
var _signs: Array[Label3D] = []
var _visits: Dictionary = {}
var _materials: Dictionary = {}
var _box_shapes: Dictionary[Vector3, BoxMesh] = {}
var _scout_map := ScoutMap.new()
var _scout_pin := Label.new()
var _map_drive_release := false
var _shot_pending := false
var _shutter_dirty_draw := 0
var _shutter_root := RID()
var _shutter_update_mode := RenderingServer.VIEWPORT_UPDATE_DISABLED
var _release_s_before_driving := false
var _roll := CaptureRoll.new()
var _photo_support := PhotoSupport.new()
var _support_receipts: Dictionary = {}
var _review_geometry_digest := ""
var _review_geometry_by_id: Dictionary = {}
var _review_geometry_by_lens_pose: Dictionary = {}
var _viewing := -1
# One previous display texture, never a separate decoded image or raw record.
var _prior_preview_index := -1
var _prior_preview_texture: Texture2D
# One additional 640 × 360 texture for back-and-forth review of three
# photos, released on closing. Never used by the protected Office viewer.
var _older_preview_index := -1
var _older_preview_texture: Texture2D
var _pair_reference := -1
var _pair_reference_texture: Texture2D
var _recon_overlay_draw_lease := preload("res://campaign/hist_01_pair_render_lease.gd").new()
var _office_idle_lease := preload("res://campaign/hist_01_office_idle_lease.gd").new()
var _world_idle_lease := preload("res://campaign/hist_01_office_idle_lease.gd").new()
var _world_idle_enabled := false
var _photo_idle_enabled := false
var _scout_idle_enabled := false
var _roll_idle_enabled := false
var _commission_idle_enabled := false
var _world_idle_s := 0.0
var _pitch_deg := 0.0
var _yaw_deg := 0.0
var _revisit_index := -1
var _revisit_source := ""
var _office_approach := Route.local_position(OFFICE_APPROACH)
var _spotter_hazard: Node3D
var _hazard_status: Label


func _ready() -> void:
	# The authored Recon world is static when the cart is stationary.
	# Limit this to the standalone native Compatibility path. Fixed-step
	# recordings, automated frame routes and other renderers are unchanged.
	var window := get_viewport() as Window
	_world_idle_enabled = window != null and window == get_tree().root and not window.is_embedded() \
		and DisplayServer.get_name().to_lower() == "x11" \
		and RenderingServer.get_current_rendering_method() == "gl_compatibility" \
		and Engine.get_write_movie_path().is_empty() and not "--fixed-fps" in OS.get_cmdline_args()
	_photo_idle_enabled = _world_idle_enabled
	_scout_idle_enabled = _world_idle_enabled
	_roll_idle_enabled = _world_idle_enabled
	_commission_idle_enabled = _world_idle_enabled
	_mark_shutter_dirty()
	get_viewport().size_changed.connect(_mark_shutter_dirty)
	var root_window := get_viewport() as Window
	if root_window != null:
		root_window.focus_exited.connect(_mark_shutter_dirty)
		if _world_idle_enabled:
			root_window.focus_entered.connect(_mark_shutter_dirty)
		root_window.visibility_changed.connect(_mark_shutter_dirty)
	get_viewport().size_changed.connect(_sync_recon_overlay_draw)
	_photo_pair.item_rect_changed.connect(_sync_recon_overlay_draw)
	_photo_pair.visibility_changed.connect(_sync_recon_overlay_draw)
	_photo_preview.item_rect_changed.connect(_sync_recon_overlay_draw)
	_photo_preview.visibility_changed.connect(_sync_recon_overlay_draw)
	_roll_summary.item_rect_changed.connect(_sync_recon_overlay_draw)
	_roll_summary.visibility_changed.connect(_sync_recon_overlay_draw)
	_commission.item_rect_changed.connect(_sync_recon_overlay_draw)
	_commission.visibility_changed.connect(_sync_recon_overlay_draw)
	for frontage: Array in Route.FRONTAGES:
		_sites.append(Route.local_position(frontage))
	_build_route()
	_build_office_marker()
	_configure_photo_geometry()
	_build_cart()
	_scout_pin.name = "ScoutPin"
	_scout_pin.position = Vector2(16, $HUD/Revisit.offset_bottom + 2)
	_scout_pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scout_pin.add_theme_color_override("font_color", ScoutMap.MINT)
	_scout_pin.add_theme_constant_override("outline_size", 5)
	_scout_pin.hide()
	$HUD.add_child(_scout_pin)
	_scout_map.name = "ScoutMap"
	_scout_map.hide()
	$HUD.add_child(_scout_map)
	_scout_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scout_map.item_rect_changed.connect(_sync_recon_overlay_draw)
	_scout_map.visibility_changed.connect(_sync_recon_overlay_draw)
	$HUD/CustodyControls.text = "M: map   " + $HUD/CustodyControls.text
	_custody_view.revisit_requested.connect(_pin_revisit)
	_custody_view.item_rect_changed.connect(_sync_recon_overlay_draw)
	_custody_view.visibility_changed.connect(_sync_recon_overlay_draw)
	_custody_view.geometry_preview = _project_review_selection
	$HUD/Commission/Back.pressed.connect(_close_commission)
	_follow_cart()


func _physics_process(delta: float) -> void:
	if _release_s_before_driving and not Input.is_physical_key_pressed(KEY_S):
		_release_s_before_driving = false
	if _map_drive_release and not _map_drive_key_held():
		_map_drive_release = false
	if _scout_map.visible or _shot_pending or _photo_preview.visible or _custody_view.visible or _roll_summary.visible or _commission.visible:
		if _spotter_hazard != null:
			_spotter_hazard.interrupt_cleaning()
			_hazard_status.hide()
		if _static_live_photo() or _static_scout_map() or _static_roll_summary() or _static_commission():
			_tick_world_idle(delta, true)
		else:
			_reset_world_idle()
		return
	var direction := _drive_intent()
	if direction == Vector2.ZERO:
		if _spotter_hazard == null:
			_tick_world_idle(delta)
		else:
			_step_spotters(delta, 0.0)
		return
	_reset_world_idle()
	var speed:=1.0 if _spotter_hazard!=null and _spotter_hazard.mud_enabled and Input.is_physical_key_pressed(KEY_SHIFT) else CART_SPEED
	if _spotter_hazard!=null and _spotter_hazard.dog_stumble_s()>0.0:speed=minf(speed,1.0)
	var move := direction.normalized() * speed * delta
	var limits := _route_x_limits()
	var next_x := clampf(_cart.position.x + move.x, limits.x, limits.y)
	var next_z := clampf(_cart.position.z + move.y, 0.0, MAX_SETBACK_M)
	var distance := Vector2(next_x - _cart.position.x, next_z - _cart.position.z).length() if _spotter_hazard != null else 0.0
	if next_x != _cart.position.x or next_z != _cart.position.z:
		_mark_shutter_dirty()
		_cart.position = Vector3(next_x, _cart.position.y, next_z)
		_follow_cart()
	if _spotter_hazard != null:
		_step_spotters(delta, distance / delta if delta > 0.0 else 0.0)


func _ensure_scout_hazards() -> void:
	if _spotter_hazard == null:
		_spotter_hazard = SpotterHazard.new()
		add_child(_spotter_hazard)
		_spotter_hazard.setup()
		_hazard_status = Label.new()
		_hazard_status.name = "SpotterStatus"
		_hazard_status.position = Vector2(16, 486)
		_hazard_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hazard_status.add_theme_font_size_override("font_size", 17)
		_hazard_status.add_theme_constant_override("outline_size", 7)
		_hazard_status.add_theme_color_override("font_color", Color("#ffe0a1"))
		$HUD.add_child(_hazard_status)
		$HUD.move_child(_hazard_status, _photo_preview.get_index())


func _toggle_spotters()->void:
	_ensure_scout_hazards()
	_spotter_hazard.toggle()
	_hazard_status.text = _spotter_hazard.status_text()
	_hazard_status.show()
	_mark_shutter_dirty()


func _toggle_mud()->void:
	_ensure_scout_hazards()
	_spotter_hazard.toggle_mud()
	_hazard_status.text=_spotter_hazard.status_text()
	_hazard_status.show()
	_mark_shutter_dirty()


func _toggle_alley_dog()->void:
	_ensure_scout_hazards()
	_spotter_hazard.toggle_dog()
	_hazard_status.text=_spotter_hazard.status_text()
	_hazard_status.show()
	_mark_shutter_dirty()


func _toggle_pigeons()->void:
	_ensure_scout_hazards()
	_spotter_hazard.toggle_pigeons(_cart.global_position)
	_hazard_status.text=_spotter_hazard.status_text()
	_hazard_status.show()
	_mark_shutter_dirty()


func _step_spotters(delta: float, speed_mps: float) -> void:
	# The original source uses physical seconds, not the game calendar.
	# Actual clamped cart displacement (not requested velocity) governs cleaning.
	var previous: String = _hazard_status.text
	var changed: bool = _spotter_hazard.step(delta, _cart.global_position, speed_mps,
		Input.is_physical_key_pressed(KEY_L))
	_hazard_status.text = _spotter_hazard.status_text()
	_hazard_status.show()
	if changed or previous != _hazard_status.text:
		_mark_shutter_dirty()
	# Visible actors blink and turn; the stationary world-idle lease must
	# not freeze their display while this opt-in rehearsal is active.
	_reset_world_idle()


func _input(event: InputEvent) -> void:
	# Restore full rendering before input handlers can move the cart or
	# open a view, especially before the separate shutter viewport draws.
	_reset_world_idle()
	# Any input might change either the street or the HUD. An ordinary C
	# press only schedules the shutter; it doesn't alter the visible view.
	var inert_key: bool = event is InputEventKey and (not event.pressed or event.echo)
	if not inert_key and not (event is InputEventKey and event.pressed and not event.echo
			and event.physical_keycode == KEY_C and not _shot_pending and not _photo_preview.visible):
		_mark_shutter_dirty()
	if not _scout_map.visible or not event is InputEventKey:
		return
	get_viewport().set_input_as_handled()
	if not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if key in [KEY_M, KEY_ESCAPE]:
		_map_drive_release = _map_drive_key_held()
		_scout_map.end()
		_sync_scout_pin()
	else:
		_scout_map.route_key(key)


func _unhandled_key_input(event: InputEvent) -> void:
	if event.physical_keycode == KEY_S and not event.pressed:
		_release_s_before_driving = false
	if not event.pressed or event.echo:
		return
	if _commission.visible:
		get_viewport().set_input_as_handled()
		if event.physical_keycode == KEY_S:
			_release_s_before_driving = true
		if event.physical_keycode == KEY_ESCAPE:
			_close_commission()
		return
	if _custody_view.visible:
		get_viewport().set_input_as_handled()
		if event.physical_keycode == KEY_S:
			_release_s_before_driving = true
		_office_idle_lease.release()
		_custody_view.route_key(event)
		_sync_recon_overlay_draw()
		return
	if _roll_summary.visible:
		get_viewport().set_input_as_handled()
		if event.physical_keycode == KEY_S:
			_release_s_before_driving = true
		if event.physical_keycode in [KEY_F, KEY_ESCAPE]:
			_roll_summary.hide()
		return
	if _photo_preview.visible or _shot_pending:
		get_viewport().set_input_as_handled()
		if event.physical_keycode == KEY_S:
			_release_s_before_driving = true
		if _photo_preview.visible:
			if _photo_pair.visible:
				if event.physical_keycode in [KEY_P, KEY_ESCAPE]:
					_close_photo_pair()
			elif event.physical_keycode == KEY_P:
				_compare_photo_key()
			elif event.physical_keycode in [KEY_C, KEY_R, KEY_ESCAPE]:
				_clear_pair_reference()
				_prior_preview_index = -1
				_prior_preview_texture = null
				_older_preview_index = -1
				_older_preview_texture = null
				_photo_preview.hide()
			elif event.keycode in [KEY_LEFT, KEY_RIGHT]:
				var next := _viewing + (1 if event.keycode == KEY_RIGHT else -1)
				if next >= 0 and next < _roll.capture_count():
					_open_photo(next)
		return
	match event.physical_keycode:
		KEY_J:
			get_viewport().set_input_as_handled()
			_toggle_pigeons()
		KEY_G:
			get_viewport().set_input_as_handled()
			_toggle_alley_dog()
		KEY_N:
			get_viewport().set_input_as_handled()
			_toggle_mud()
		KEY_H:
			get_viewport().set_input_as_handled()
			_toggle_spotters()
		KEY_M:
			get_viewport().set_input_as_handled()
			if _drive_intent() == Vector2.ZERO:
				var limits := _route_x_limits()
				var lane := Rect2(limits.x, 0.0, limits.y - limits.x, MAX_SETBACK_M)
				var cart := _cart.global_position
				var aim := RawImage.pose_in_enu(RawImage.optical_pose(cart, _pitch_deg, _yaw_deg))
				_scout_map.begin(_sites, lane, cart, aim.forward_enu, _closest_frontage())
		KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			get_tree().change_scene_to_file("res://campaign/story_briefing.tscn")
		KEY_SPACE:
			get_viewport().set_input_as_handled()
			_inspect()
		KEY_C:
			get_viewport().set_input_as_handled()
			_take_photo()
		KEY_U:
			get_viewport().set_input_as_handled()
			_protect_current_roll()
		KEY_O:
			get_viewport().set_input_as_handled()
			if not _custody_view.open_local():
				_status.text = "No protected copies yet. Use U to protect the current photo roll."
			elif Input.is_physical_key_pressed(KEY_S):
				_release_s_before_driving = true
		KEY_B:
			get_viewport().set_input_as_handled()
			_revisit_index = -1
			_revisit_source = ""
			_update_revisit()
		KEY_F:
			get_viewport().set_input_as_handled()
			_show_roll_summary()
		KEY_T:
			get_viewport().set_input_as_handled()
			_pitch_deg = UPPER_PITCH_DEG if _pitch_deg == 0.0 else 0.0
			_update_aim_label()
		KEY_Q, KEY_E:
			get_viewport().set_input_as_handled()
			# Original E early-dog interaction precedes other uses of E.
			# A Scout with no active dog retains the exact camera yaw control.
			if event.physical_keycode==KEY_E and _spotter_hazard!=null and _spotter_hazard.pacify_dog():
				_hazard_status.text=_spotter_hazard.status_text()
				_mark_shutter_dirty()
				return
			if _drive_intent() != Vector2.ZERO:
				_status.text = "Stop the cart before turning the camera."
				return
			var turn := -YAW_STEP_DEG if event.physical_keycode == KEY_Q else YAW_STEP_DEG
			_yaw_deg = clampf(_yaw_deg + turn, -YAW_STEP_DEG, YAW_STEP_DEG)
			_update_aim_label()
		KEY_R:
			get_viewport().set_input_as_handled()
			if _roll.capture_count() > 0:
				_open_photo(_roll.capture_count() - 1)
			else:
				_status.text = "No raw photos yet. Use C while stopped at a numbered frontage."


func current_roll_framing() -> Dictionary:
	var receipts: Array[Dictionary] = []
	for index in _roll.capture_count():
		var receipt := _read_support_receipt(index)
		if not receipt.is_empty():
			receipts.append(receipt)
	return _photo_support.summarize_receipts(receipts)


## This live, simulated visibility list is not a list of accepted photos.
func current_roll_visible_facades() -> Array:
	var visible: Dictionary = {}
	for index in _roll.capture_count():
		var receipt := _read_support_receipt(index)
		if receipt.get("facade_visibility_profile") != PhotoSupport.FACADE_VISIBILITY_PROFILE:
			continue
		for face: Dictionary in receipt.get("simulated_visible_facades", []):
			visible[face.id] = true
	var ids := visible.keys()
	ids.sort()
	return ids


# Geometry only. Stored metadata was checked by custody; this does not
# assess image eligibility, masks, or a product, and saves nothing.
func _project_review_selection(verified_digest: String, metadata: Array[Dictionary]) -> Dictionary:
	# Scope cached facts to one checksum-verified batch and this static scene.
	# Reopening review or changing selection does not recast the same rays.
	if verified_digest != _review_geometry_digest:
		_review_geometry_digest = verified_digest
		_review_geometry_by_id.clear()
		_review_geometry_by_lens_pose.clear()
	var receipts: Array[Dictionary] = []
	var visible: Dictionary = {}
	for item: Dictionary in metadata:
		var id: String = item.capture_id
		var geometry: Dictionary = _review_geometry_by_id.get(id, {})
		if geometry.is_empty():
			if item.get("camera_profile") != RawImage.PROFILE:
				return {}
			# At a stationary retake, only the validated lens and pose drive
			# the geometry. Keep their facts in this batch; a photo retains
			# its own ID, custody, mask, and quality result.
			var context := [item.pose, item.intrinsics_px]
			if item.has("photo_environment"):context.append(item.photo_environment)
			var key := var_to_bytes(context)
			var matched: Dictionary = _review_geometry_by_lens_pose.get(key, {})
			if matched.is_empty():
				geometry = _project_review_photo(item)
				if geometry.is_empty():
					return {}
				_review_geometry_by_lens_pose[key] = geometry
			else:
				var receipt: Dictionary = matched.receipt.duplicate()
				receipt.capture_id = id
				geometry = {"receipt": receipt, "visible": matched.visible}
			_review_geometry_by_id[id] = geometry
		receipts.append(geometry.receipt)
		for face: Dictionary in geometry.visible:
			visible[face.id] = true
	var summary := _photo_support.summarize_receipts(receipts)
	var unseen := PackedInt32Array()
	var visible_without_cells := PackedInt32Array()
	for index in Route.FRONTAGES.size():
		var id: String = Route.FRONTAGES[index][0]
		if not visible.has(id):
			unseen.append(index + 1)
		elif id not in summary.frontages_with_candidates:
			visible_without_cells.append(index + 1)
	return {"facades": visible.size(), "cells": summary.candidate_cell_ids.size(),
		"unseen": _format_frontage_ranges(unseen),
		"visible_without_cells": _format_frontage_ranges(visible_without_cells)}


static func _format_frontage_ranges(indices: PackedInt32Array) -> String:
	var ranges := PackedStringArray()
	var first := -1
	var last := -1
	for number: int in indices:
		if first < 0:
			first = number
		elif number != last + 1:
			ranges.append("%02d" % first if first == last else "%02d–%02d" % [first, last])
			first = number
		last = number
	if first >= 0:
		ranges.append("%02d" % first if first == last else "%02d–%02d" % [first, last])
	return "none" if ranges.is_empty() else ", ".join(ranges)


func _project_review_photo(item: Dictionary) -> Dictionary:
	if item.get("camera_profile") != RawImage.PROFILE:
		return {}
	var pose: Dictionary = item.pose
	var basis := Basis(_local_view_axis(pose.right_enu), -_local_view_axis(pose.down_enu),
		-_local_view_axis(pose.forward_enu))
	if not basis.is_finite() or absf(basis.determinant() - 1.0) > 0.001:
		return {}
	var position := Frame.to_local(PackedFloat64Array(pose.origin_enu_m), PackedFloat64Array(Route.ORIGIN_ENU))
	var optic := Transform3D(basis, position)
	var previous := _photo_support.dynamic_blocker_snapshot()
	var captured: Array = []
	if item.has("photo_environment"):
		if not RawImage.valid_photo_environment(item.photo_environment):return {}
		captured = item.photo_environment.dynamic_blockers
	if not _photo_support.set_dynamic_blockers(captured):return {}
	var geometry := {
		"receipt": _photo_support.receipt(item.capture_id, optic, item.intrinsics_px),
		"visible": _photo_support.visible_facades(optic, item.intrinsics_px),
	}
	_photo_support.set_dynamic_blockers(previous)
	return geometry

static func _local_view_axis(enu: Array) -> Vector3:
	return Vector3(enu[0], enu[2], -enu[1])


func _show_roll_summary() -> void:
	var summary := current_roll_framing()
	var groups: Array = summary.frontages_with_candidates
	$HUD/RollSummary/Count.text = "Unique candidate cells: %d" % summary.candidate_cell_ids.size()
	var seen := current_roll_visible_facades()
	var without_cells := PackedStringArray()
	for id: String in seen:
		if id not in groups:
			without_cells.append(id.right(2))
	var readout := "Simulated visible facades: %d" % seen.size()
	if not without_cells.is_empty():
		var sample := ", ".join(without_cells.slice(0, 4))
		readout += " · No complete cells: " + sample
		if without_cells.size() > 4:
			readout += " (+%d more)" % (without_cells.size() - 4)
	$HUD/RollSummary/Visibility.text = readout
	var rows := PackedStringArray()
	var row := PackedStringArray()
	for id: String in groups:
		row.append(id)
		if row.size() == 5:
			rows.append("     ".join(row))
			row.clear()
	if not row.is_empty():
		rows.append("     ".join(row))
	if _roll.capture_count() == 0:
		rows.append("The live roll is empty.")
	elif rows.is_empty():
		rows.append("No whole lower-strip cells in the current roll.")
	$HUD/RollSummary/FrontageIds.text = "\n".join(rows)
	if Input.is_physical_key_pressed(KEY_S):
		_release_s_before_driving = true
	_roll_summary.show()


func _protect_current_roll() -> void:
	if _drive_intent() != Vector2.ZERO:
		_status.text = "Stop the cart before protecting a copy."
		return
	var records := []
	for index in _roll.capture_count():
		records.append(_roll.snapshot_at(index))
	var reply: Dictionary = _custody_view.protect_local(records)
	match reply.status:
		"protected":
			_status.text = "Verified local copy %02d protected. The cart roll is unchanged." % reply.slot
		"already_protected":
			_status.text = "Matching local copy %02d was already protected." % reply.slot
		"empty":
			_status.text = "No raw photos yet. Nothing to protect."
		"full":
			_status.text = "Eight protected copies already stored. The cart roll is unchanged."
		"interrupted_or_busy":
			_status.text = "Local transfer busy or interrupted. The cart roll is unchanged."
		_:
			_status.text = "Local copy could not be verified. The cart roll is unchanged."


# The live roll and the two-photo comparison are immutable while the
# viewer is not interacting. Reuse the same local power lease only while
# its independently checked opaque overlay already owns world suppression.
func _static_live_photo() -> bool:
	if not _photo_idle_enabled or not _photo_preview.is_visible_in_tree() or _shot_pending \
			or _scout_map.is_visible_in_tree() or _custody_view.is_visible_in_tree() \
			or _roll_summary.is_visible_in_tree() or _commission.is_visible_in_tree() \
			or not _recon_overlay_draw_lease.owns(get_viewport()):
		return false
	if _photo_pair.is_visible_in_tree():
		return $HUD/PhotoPair/ReferenceImage.texture != null and $HUD/PhotoPair/CompareImage.texture != null
	return $HUD/PhotoPreview/Image.texture != null


# Scout's map uses a frozen cart/heading snapshot. Cursor and pin
# mutations go through _input, which releases the idle lease before redraw.
func _static_scout_map() -> bool:
	var viewport := get_viewport()
	return _scout_idle_enabled and _scout_map.is_visible_in_tree() and not _shot_pending \
		and not _photo_preview.is_visible_in_tree() and not _photo_pair.is_visible_in_tree() \
		and not _custody_view.is_visible_in_tree() and not _roll_summary.is_visible_in_tree() \
		and not _commission.is_visible_in_tree() and _recon_overlay_draw_lease.owns(viewport) \
		and _scout_map.covers_world(viewport.get_visible_rect())


# The provisional roll report is recomputed on open; its labels do not
# change while the modal blocks camera and driving input. Only the exact
# exclusive, full-screen opaque canvas may use the power lease.
func _static_roll_summary() -> bool:
	var viewport := get_viewport()
	return _roll_idle_enabled and _roll_summary.is_visible_in_tree() and not _shot_pending \
		and not _photo_preview.is_visible_in_tree() and not _photo_pair.is_visible_in_tree() \
		and not _custody_view.is_visible_in_tree() and not _scout_map.is_visible_in_tree() \
		and not _commission.is_visible_in_tree() and _recon_overlay_draw_lease.owns(viewport) \
		and _roll_summary.color.a == 1.0 and _roll_summary.modulate.a == 1.0 \
		and _roll_summary.self_modulate.a == 1.0 and _roll_summary.material == null \
		and not _roll_summary.use_parent_material \
		and _roll_summary.get_global_transform_with_canvas().is_equal_approx(Transform2D.IDENTITY) \
		and _roll_summary.get_global_rect().encloses(viewport.get_visible_rect())


# The first-visit commission is an immutable read-only board. It may
# use the same native idle power lease only while it exclusively owns
# the entire opaque display and no shutter/other overlay needs a draw.
func _static_commission() -> bool:
	var viewport := get_viewport()
	return _commission_idle_enabled and _commission.is_visible_in_tree() and not _shot_pending \
		and not _photo_preview.is_visible_in_tree() and not _photo_pair.is_visible_in_tree() \
		and not _custody_view.is_visible_in_tree() and not _scout_map.is_visible_in_tree() \
		and not _roll_summary.is_visible_in_tree() and _recon_overlay_draw_lease.owns(viewport) \
		and _commission.color.a == 1.0 and _commission.modulate.a == 1.0 \
		and _commission.self_modulate.a == 1.0 and _commission.material == null \
		and not _commission.use_parent_material \
		and _commission.get_global_transform_with_canvas().is_equal_approx(Transform2D.IDENTITY) \
		and _commission.get_global_rect().encloses(viewport.get_visible_rect())


func _tick_world_idle(delta: float, world_suppressed := false) -> void:
	if not _world_idle_enabled:
		return
	var window := get_viewport() as Window
	if _map_drive_key_held() or window == null or not window.visible \
			or window.mode != Window.MODE_WINDOWED or window.disable_3d != world_suppressed \
			or not RenderingServer.render_loop_enabled:
		_reset_world_idle()
		return
	_world_idle_s = minf(WORLD_IDLE_DELAY_S, _world_idle_s + delta)
	if _world_idle_s >= WORLD_IDLE_DELAY_S:
		_world_idle_lease.acquire()


func _reset_world_idle() -> void:
	if _world_idle_s == 0.0:
		return
	_world_idle_s = 0.0
	_world_idle_lease.release()


func _mark_shutter_dirty() -> void:
	_reset_world_idle()
	_shutter_dirty_draw = Engine.get_frames_drawn()
	_restore_shutter_window()


func _hold_presented_shutter_window() -> void:
	# Only an unchanged, already-presented standalone X11 Compatibility
	# frame can stand in for the street draw while the separate optic draws.
	var window := get_viewport() as Window
	if window == null or window != get_tree().root or window.is_embedded() \
			or not window.visible or window.mode != Window.MODE_WINDOWED or window.disable_3d \
			or DisplayServer.get_name().to_lower() != "x11" \
			or RenderingServer.get_current_rendering_method() != "gl_compatibility" \
			or Engine.get_frames_drawn() <= _shutter_dirty_draw:
		return
	var rid := window.get_viewport_rid()
	var mode := RenderingServer.viewport_get_update_mode(rid)
	if mode != RenderingServer.VIEWPORT_UPDATE_WHEN_VISIBLE and mode != RenderingServer.VIEWPORT_UPDATE_ALWAYS:
		return
	_shutter_root = rid
	_shutter_update_mode = mode
	RenderingServer.viewport_set_update_mode(rid, RenderingServer.VIEWPORT_UPDATE_DISABLED)


func _restore_shutter_window() -> void:
	if not _shutter_root.is_valid():
		return
	if RenderingServer.viewport_get_update_mode(_shutter_root) == RenderingServer.VIEWPORT_UPDATE_DISABLED:
		RenderingServer.viewport_set_update_mode(_shutter_root, _shutter_update_mode)
	_shutter_root = RID()


# Live traffic integration registers opaque acquisition-layer meshes.
# Build this detached world-bound snapshot only at the shutter; static
# building bands and previous photo receipts are never rebuilt or edited.
func _dynamic_shutter_bounds() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var actors := get_tree().get_nodes_in_group("hist01_dynamic_photo_blocker")
	actors.sort_custom(func(a: Node, b: Node):return String(a.get_path()) < String(b.get_path()))
	for actor: Node in actors:
		if not is_ancestor_of(actor) or not actor is Node3D or not actor.is_visible_in_tree():
			continue
		if actor is MeshInstance3D:
			var visual := actor as MeshInstance3D
			if visual.mesh != null and (visual.layers & 1) != 0:
				result.append({"id":String(visual.get_path()),"bounds":visual.global_transform * visual.mesh.get_aabb()})
			continue
		# A rig can contain many opaque meshes. One conservative union per
		# actor avoids pretending its label or every separate limb is a
		# different moving obstacle; dynamic geometry is still a preview.
		var found := false
		var bounds := AABB()
		for child in actor.find_children("*", "MeshInstance3D", true, false):
			var mesh := child as MeshInstance3D
			if mesh.mesh == null or not mesh.is_visible_in_tree() or (mesh.layers & 1) == 0:
				continue
			var opaque := false
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(surface)
				if material == null or not material is BaseMaterial3D or material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
					opaque = true
					break
			if not opaque:
				continue
			var piece := mesh.global_transform * mesh.mesh.get_aabb()
			bounds = bounds.merge(piece) if found else piece
			found = true
		if found:
			result.append({"id":String(actor.get_path()), "bounds":bounds})
	return result


# Draw an opaque flyer into the sensor viewport itself. The visible raw
# PNG, its checksum and acquisition metadata all have the same fraction.
func _attach_lens_obstruction(sensor: SubViewport, fraction: float) -> void:
	var width := roundi(RawImage.IMAGE_SIZE.x * fraction)
	if width <= 0:
		return
	var overlay := CanvasLayer.new()
	overlay.name = "LensObstruction"
	sensor.add_child(overlay)
	var paper := ColorRect.new()
	paper.name = "Flyer"
	paper.size = Vector2(width, RawImage.IMAGE_SIZE.y)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _spotter_hazard!=null and _spotter_hazard.last_splatter_kind in ["mud","pigeon"]:
		var pigeon:bool=_spotter_hazard.last_splatter_kind=="pigeon"
		paper.name="PigeonSplatter" if pigeon else "Mud"
		paper.size=Vector2(RawImage.IMAGE_SIZE)
		var mud_material:=ShaderMaterial.new()
		mud_material.shader=PigeonShader if pigeon else MudShader
		mud_material.set_shader_parameter("obstruction_width",width)
		paper.material=mud_material
	else:
		var material := ShaderMaterial.new()
		material.shader = FlyerShader
		paper.material = material
	overlay.add_child(paper)


func _take_photo() -> void:
	_reset_world_idle()
	var i := _closest_frontage()
	if _drive_intent() != Vector2.ZERO:
		_status.text = "Stop the cart before taking a photo."
		return
	if absf(_sites[i].x - _cart.position.x) > INSPECTION_WINDOW_M:
		_status.text = "Move alongside a numbered frontage before taking a photo."
		return
	if not _roll.can_begin_capture():
		_report_full_roll()
		return
	if DisplayServer.get_name() == "headless":
		_status.text = "Photo preview requires a rendered game window."
		return

	_shot_pending = true
	var pose := RawImage.optical_pose(_cart.global_position, _pitch_deg, _yaw_deg)
	var trigger := Time.get_ticks_usec()
	var sensor := SubViewport.new()
	sensor.size = RawImage.IMAGE_SIZE
	sensor.world_3d = get_world_3d()
	sensor.render_target_update_mode = SubViewport.UPDATE_DISABLED
	sensor.gui_disable_input = true
	add_child(sensor)

	var optic := Camera3D.new()
	optic.keep_aspect = Camera3D.KEEP_HEIGHT
	optic.fov = RawImage.FOV_Y_DEG
	optic.cull_mask = 1  # Actual world surfaces, without recon markers or cart.
	sensor.add_child(optic)
	optic.global_transform = pose
	optic.make_current()
	# Spotter clock is frozen while this shutter is pending, so the
	# rendered mask and immutable metadata use the same physical state.
	var lens_fraction: float = _spotter_hazard.obstruction if _spotter_hazard != null else 0.0
	_attach_lens_obstruction(sensor, lens_fraction)
	_hold_presented_shutter_window()
	sensor.render_target_update_mode = SubViewport.UPDATE_ONCE
	# Dynamic actors can move after the key press. Sample on the actual
	# pre-draw signal, before the viewport presents the recorded frame.
	var live := get_tree().has_group("hist01_dynamic_photo_blocker") or _spotter_hazard != null
	var geometry_ok := true
	if live:
		await RenderingServer.frame_pre_draw
		geometry_ok = _photo_support.set_dynamic_blockers(_dynamic_shutter_bounds())
	else:
		geometry_ok = _photo_support.set_dynamic_blockers([])
	await RenderingServer.frame_post_draw
	_restore_shutter_window()
	if not geometry_ok:
		sensor.queue_free()
		_shot_pending = false
		_status.text = "Moving obstacle geometry unavailable. Recollect this photograph."
		return

	var pixels := sensor.get_texture().get_image()
	var environment := {}
	if live:
		environment = {"dynamic_blockers":_photo_support.dynamic_blocker_snapshot(),"lens_obstruction_fraction":lens_fraction}
	var outcome := _roll.append_render(pixels, pose, Route.FRONTAGES[i][0], trigger, environment)
	sensor.queue_free()
	_shot_pending = false
	if outcome == "full":
		_report_full_roll()
	elif outcome != "captured":
		_status.text = "No rendered photograph was available. Nothing was recorded."
	else:
		var index := _roll.capture_count() - 1
		var metadata := _roll.metadata_at(index)
		var id: String = metadata.capture_id
		_support_receipts[id] = _photo_support.live_capture_geometry(id, pose, metadata.intrinsics_px)
		$HUD/CaptureCount.text = "Raw photos: %d" % _roll.capture_count()
		_open_photo(index, pixels)
		_status.text = ("Raw photo added; lens exceeds 20%. Retake after cleaning."
			if lens_fraction > 0.2 else "Raw photo added. Visits, quality and delivery are unchanged.")


func _report_full_roll() -> void:
	_status.text = "Photo roll full. New image not added; previous photos are kept."


func _open_photo(index: int, direct_pixels: Image = null) -> void:
	_reset_world_idle()
	var metadata := _roll.metadata_at(index)
	if metadata.is_empty():
		return
	var image_control: TextureRect = $HUD/PhotoPreview/Image
	# This texture and index belong only to the append-only live roll.
	# The protected viewer owns a separate texture and selection.
	if direct_pixels != null or index != _viewing or image_control.texture == null:
		var previous := image_control.texture
		if direct_pixels != null and previous != null and index != _viewing \
				and _roll.same_encoding(index, _viewing):
			# A just-appended stationary retake has precisely the same PNG
			# bytes as the retained, immutable live preview. Keep its GPU
			# texture, while the new capture gets its own ID and receipt.
			pass
		elif direct_pixels == null and index == _pair_reference and _pair_reference_texture != null:
			# The pinned image is immutable and belongs to this live roll.
			# Returning to it does not need another PNG decode or texture.
			image_control.texture = _pair_reference_texture
		elif direct_pixels == null and index == _prior_preview_index and _prior_preview_texture != null:
			image_control.texture = _prior_preview_texture
		elif direct_pixels == null and index == _older_preview_index and _older_preview_texture != null:
			image_control.texture = _older_preview_texture
		else:
			var pixels := direct_pixels if direct_pixels != null else _roll.image_at(index)
			if pixels == null:
				return
			image_control.texture = ImageTexture.create_from_image(pixels)
		# Only successful selections in this open, append-only roll can
		# replace its two slots. If the prior one is now displayed, keep
		# the remaining older image rather than retaining a duplicate.
		if _photo_preview.visible and index != _viewing and previous != null:
			if index != _prior_preview_index:
				_older_preview_index = _prior_preview_index
				_older_preview_texture = _prior_preview_texture
			_prior_preview_index = _viewing
			_prior_preview_texture = previous
	_viewing = index
	$HUD/PhotoPreview/Heading.text = "Simulated raw image · intended frontage " + metadata.intended_frontage.right(2)
	# A stored photo keeps its own orientation even after the cart is re-aimed.
	var up_component: float = metadata.pose.forward_enu[2]
	var captured_pitch := rad_to_deg(asin(clampf(up_component, -1.0, 1.0)))
	$HUD/PhotoPreview/Calibration.text = "640 × 360 · Pinhole · Ideal pose (not GNSS) · " + _aim_label(captured_pitch, RawImage.enu_yaw_degrees(metadata.pose.forward_enu))
	$HUD/PhotoPreview/Ordinal.text = "#%s · %d / %d" % [
		metadata.capture_id.right(4), index + 1, _roll.capture_count()]
	var receipt: Dictionary = _support_receipts.get(metadata.capture_id, {})
	if receipt.is_empty():
		$HUD/PhotoPreview/FrameCandidates.text = "No lower-strip framing receipt for this photo."
	else:
		var spans: Dictionary = receipt.projected_min_side_px
		var minimum := INF
		for span: float in spans.values():
			minimum = minf(minimum, span)
		var scale := ("min side %.0f px" % minimum) if is_finite(minimum) else "no projected size"
		$HUD/PhotoPreview/FrameCandidates.text = "%d framed lower-strip cells · %s · no coverage credit" % [
			receipt.candidate_cell_ids.size(), scale]
	var visible := PackedStringArray()
	for facade: Dictionary in receipt.get("simulated_visible_facades", []):
		visible.append(facade.id)
	$HUD/PhotoPreview/VisibleFacades.text = "Simulated visible facades: %s (scene IDs; no credit)" % (
		", ".join(visible) if not visible.is_empty() else "none")
	if Input.is_physical_key_pressed(KEY_S):
		_release_s_before_driving = true
	_update_photo_footer()
	_photo_preview.show()


func _clear_pair_reference() -> void:
	_pair_reference = -1
	_pair_reference_texture = null


func _compare_photo_key() -> void:
	_reset_world_idle()
	var current: Texture2D = $HUD/PhotoPreview/Image.texture
	if _pair_reference == _viewing:
		_clear_pair_reference()
		_update_photo_footer()
		return
	if _pair_reference < 0:
		# The live roll is append-only, so retain just this already
		# rendered reference until it is unpinned or the preview closes.
		if current != null:
			_pair_reference = _viewing
			_pair_reference_texture = current
		_update_photo_footer()
		return
	var reference := _roll.metadata_at(_pair_reference)
	var comparison := _roll.metadata_at(_viewing)
	if reference.is_empty() or comparison.is_empty() or _pair_reference_texture == null or current == null:
		return
	var origin_a: Array = reference.pose.origin_enu_m
	var origin_b: Array = comparison.pose.origin_enu_m
	var east: float = origin_b[0] - origin_a[0]
	var north: float = origin_b[1] - origin_a[1]
	var up: float = origin_b[2] - origin_a[2]
	var separation := sqrt(east * east + north * north + up * up)
	$HUD/PhotoPair/ReferenceId.text = "Reference photo #%s" % reference.capture_id.right(4)
	$HUD/PhotoPair/CompareId.text = "Compared photo #%s" % comparison.capture_id.right(4)
	$HUD/PhotoPair/ReferenceImage.texture = _pair_reference_texture
	$HUD/PhotoPair/CompareImage.texture = current
	$HUD/PhotoPair/Separation.text = "Simulated optical-center separation: %.3f m" % separation
	$HUD/PhotoPair/Displacement.text = "Compared minus reference:  E %+.3f m    N %+.3f m    U %+.3f m" % [
		east, north, up]
	$HUD/PhotoPair/Meaning.text = (
		"Same optical center. The framing can change without moving the camera."
		if separation == 0.0 else "Different optical centers. This is not a feature match or depth result."
	)
	_photo_pair.show()


func _close_photo_pair() -> void:
	_reset_world_idle()
	_photo_pair.hide()
	$HUD/PhotoPair/ReferenceImage.texture = null
	$HUD/PhotoPair/CompareImage.texture = null


func _sync_recon_overlay_draw() -> void:
	_reset_world_idle()
	if not is_inside_tree():
		_recon_overlay_draw_lease.release()
		_office_idle_lease.release()
		return
	var viewport := get_viewport()
	# Only mutually exclusive, opaque read-only overlays may suppress the world.
	# A visible photo pair is eligible only while its parent preview is open.
	if _scout_map.is_visible_in_tree():
		_office_idle_lease.release()
		# Scout owns the entire opaque canvas, but only when no other view
		# or shutter could still need a world draw.
		if viewport == get_tree().root and not _shot_pending \
				and not _commission.is_visible_in_tree() and not _roll_summary.is_visible_in_tree() \
				and not _photo_preview.is_visible_in_tree() and not _photo_pair.is_visible_in_tree() \
				and not _custody_view.is_visible_in_tree() and _scout_map.covers_world(viewport.get_visible_rect()):
			_recon_overlay_draw_lease.acquire(viewport)
		else:
			_recon_overlay_draw_lease.release()
		return

	var gallery_visible := _custody_view.is_visible_in_tree()
	var commission_visible := _commission.is_visible_in_tree()
	var panel := _commission if commission_visible else _roll_summary
	if _photo_preview.is_visible_in_tree():
		panel = _photo_pair if _photo_pair.is_visible_in_tree() else _photo_preview
	if gallery_visible:
		panel = _custody_view
	var gallery_exclusive := not gallery_visible or (not commission_visible \
		and not _roll_summary.is_visible_in_tree() and not _photo_preview.is_visible_in_tree() \
		and not _photo_pair.is_visible_in_tree() and _gallery_canvas_opaque())
	if viewport == get_tree().root and not _shot_pending and gallery_exclusive \
			and (not commission_visible or (panel == _commission and not _roll_summary.is_visible_in_tree())) \
			and panel.is_visible_in_tree() and panel.color.a == 1.0 \
			and panel.modulate.a == 1.0 and panel.self_modulate.a == 1.0 \
			and panel.material == null and not panel.use_parent_material \
			and panel.get_global_transform_with_canvas().is_equal_approx(Transform2D.IDENTITY) \
			and panel.get_global_rect().encloses(viewport.get_visible_rect()):
		_recon_overlay_draw_lease.acquire(viewport)
		if panel == _custody_view and _custody_view.is_static_office_photo() 				and DisplayServer.get_name() != "headless" and Engine.get_write_movie_path().is_empty():
			_office_idle_lease.acquire()
		else:
			_office_idle_lease.release()
	else:
		_recon_overlay_draw_lease.release()
		_office_idle_lease.release()


func _gallery_canvas_opaque() -> bool:
	var owner: Node = _custody_view.get_parent()
	while owner is CanvasItem:
		if owner.modulate.a != 1.0:
			return false
		owner = owner.get_parent()
	return true


func _exit_tree() -> void:
	_reset_world_idle()
	_restore_shutter_window()
	_recon_overlay_draw_lease.release()
	_office_idle_lease.release()


func _update_photo_footer() -> void:
	var action := "P: set pair reference"
	if _pair_reference >= 0:
		var id: String = _roll.metadata_at(_pair_reference).capture_id
		action = ("P: clear reference" if _pair_reference == _viewing else "P: compare with #" + id.right(4))
	var metadata := _roll.metadata_at(_viewing)
	var lens: float = RawImage.lens_fraction(metadata)
	var lead := "Raw preview only. QC and privacy not evaluated."
	if lens > 0.2:
		lead = "Lens %.0f%% > 20%%: retake. Other QC/privacy unassessed." % (lens * 100.0)
	$HUD/PhotoPreview/Footer.text = (lead + "\n"
		+ "Left/Right: browse    %s    C/R/Esc: cart" % action)


func _update_aim_label() -> void:
	var facing := "N" if _yaw_deg == 0.0 else "%d° %s" % [absf(_yaw_deg), "E" if _yaw_deg > 0.0 else "W"]
	var tilt := "level" if _pitch_deg == 0.0 else "+%d°" % _pitch_deg
	$HUD/Optic.text = "Q/E: yaw   T: pitch   ·   %s, %s" % [facing, tilt]


func _aim_label(pitch: float, yaw: float) -> String:
	var whole_deg := roundi(pitch)
	var pitch_label := "level" if whole_deg == 0 else "%+d° up" % whole_deg
	var turn := roundi(yaw)
	if turn == 0:
		return pitch_label
	return "%d° %s of N · %s" % [absi(turn), "east" if turn > 0 else "west", pitch_label]


func camera_observation() -> Dictionary:
	return _roll.snapshot_at(_roll.capture_count() - 1)


func camera_observation_at(index: int) -> Dictionary:
	return _roll.snapshot_at(index)


func photo_support_at(index: int) -> Dictionary:
	return _read_support_receipt(index).duplicate(true)


# Live summaries only read existing evidence. Outside callers still get
# detached receipts; the private lookup never copies full capture metadata.
func _read_support_receipt(index: int) -> Dictionary:
	return _support_receipts.get(_roll.capture_id_at(index), {})


func _configure_photo_geometry() -> void:
	# Only solid, axis-aligned scene boxes on the sensor's actual draw layer.
	# The cart's separate 3D markers, photos and HUD never supply bounds.
	var sidewalk_top := 0.0
	for child: Node in get_children():
		if not child is MeshInstance3D or not child.mesh is BoxMesh or (child.layers & 1) == 0:
			continue
		var box: MeshInstance3D = child
		var shape := box.mesh.get_aabb()
		var bounds := AABB(box.position + shape.position, shape.size)
		var frontage: String = child.get_meta("photo_frontage", "")
		if child.has_meta("photo_sidewalk"):
			sidewalk_top = bounds.end.y
		if child.has_meta("photo_wall"):
			_photo_support.add_rendered_wall(frontage, bounds, sidewalk_top)
		var obstacle: String = child.get_meta("photo_obstacle", "scene_box")
		_photo_support.add_rendered_box(bounds, frontage, obstacle, child.get_meta("photo_semantic_frontage", ""))


func _route_x_limits() -> Vector2:
	return Vector2(_sites.front().x - 6.0, _office_approach.x)


func _map_drive_key_held() -> bool:
	return Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_D) \
		or Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_S) \
		or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_RIGHT)


func _sync_scout_pin() -> void:
	_scout_pin.text = _scout_map.pin_hint(_cart.global_position, INSPECTION_WINDOW_M)
	_scout_pin.visible = not _scout_pin.text.is_empty()


func _drive_intent() -> Vector2:
	if _map_drive_release:
		return Vector2.ZERO
	var west := Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var east := Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var north := Input.is_physical_key_pressed(KEY_W)
	var south := Input.is_physical_key_pressed(KEY_S) and not _release_s_before_driving
	return Vector2(int(east) - int(west), int(south) - int(north))


func _closest_frontage() -> int:
	var best := 0
	for i in range(1, _sites.size()):
		if absf(_cart.position.x - _sites[i].x) < absf(_cart.position.x - _sites[best].x):
			best = i
	return best


func _pin_revisit(frontage: String, batch_digest: String, capture_id: String) -> void:
	for index in Route.FRONTAGES.size():
		if Route.FRONTAGES[index][0] != frontage:
			continue
		_revisit_index = index
		_revisit_source = "copy %s / photo %s" % [batch_digest.left(10), capture_id.right(4)]
		_update_revisit()
		return


func _update_revisit() -> void:
	var panel: ColorRect = $HUD/Revisit
	panel.visible = _revisit_index >= 0
	if not panel.visible:
		return
	var distance := _sites[_revisit_index].x - _cart.position.x
	var location := "alongside"
	if absf(distance) > INSPECTION_WINDOW_M:
		location = "%.1f m %s along the cart route" % [absf(distance), "east" if distance > 0 else "west"]
	$HUD/Revisit/Text.text = "Manual revisit: frontage %02d · %s · %s   B: clear" % [
		_revisit_index + 1, location, _revisit_source]


func _follow_cart() -> void:
	_update_revisit()
	_sync_scout_pin()
	$HUD/Setback.text = "W/S: near / back off · %.1f m south" % _cart.position.z
	_camera.position = _cart.position + Vector3(-6.3, 3.8, 6.6)
	_camera.look_at(_cart.position + Vector3(5.3, 1.5, -4.0))
	var nearest := _closest_frontage()
	var offset := _sites[nearest].x - _cart.position.x
	var side := "east" if offset > 0.0 else "west"
	_waypoint.text = "Nearest: frontage %02d · %s" % [nearest + 1,
		"in inspection range" if absf(offset) <= INSPECTION_WINDOW_M else "%.1f m %s" % [absf(offset), side]]
	if _at_office():
		_waypoint.text = "Office curb · Space: open Office"
	elif _cart.position.x > _sites.back().x + INSPECTION_WINDOW_M:
		var east := _office_approach.x - _cart.position.x
		_waypoint.text = ("Office curb: %.1f m east" % east if east >= 3.0
			else "Office curb: W to approach")



func _at_office() -> bool:
	var offset := Vector2(_cart.position.x - _office_approach.x, _cart.position.z - _office_approach.z)
	return offset.length_squared() <= OFFICE_RADIUS_M * OFFICE_RADIUS_M


func _inspect() -> void:
	var i := _closest_frontage()
	if _drive_intent() != Vector2.ZERO:
		_status.text = "Stop the cart before opening Office review." if _at_office() \
			else "Stop the cart before inspecting a frontage."
	elif _at_office():
		if _can_read_fresh_commission():
			_commission.show()
			$HUD/Commission/Back.grab_focus()
		elif not _custody_view.open_local(true, true):
			_status.text = "No verified copy. U: protect the roll first. O: inspect local copies."
	elif absf(_sites[i].x - _cart.position.x) > INSPECTION_WINDOW_M:
		_status.text = "Move alongside a numbered frontage to inspect it."
	elif _visits.has(Route.FRONTAGES[i][0]):
		_status.text = "Frontage %02d already inspected. No photo was taken." % (i + 1)
	else:
		_visits[Route.FRONTAGES[i][0]] = true
		_signs[i].modulate = Color("#93e4b6")
		_register.text = "Recon visits: %d / %d" % [_visits.size(), _sites.size()]
		_status.text = "Frontage %02d inspected. No photo was taken." % (i + 1)
		if _visits.size() == _sites.size():
			_status.text = "All frontages inspected. This is recon only; no survey product was delivered."


func _can_read_fresh_commission() -> bool:
	if _roll.capture_count() > 0 or not _visits.is_empty():
		return false
	# A vault already present, even an unreadable/interrupted one, is not
	# a first visit. Never inspect or alter its contents to open the board.
	var vault_path := ProjectSettings.globalize_path(EvidenceStore.VAULT)
	return not DirAccess.dir_exists_absolute(vault_path) and not FileAccess.file_exists(vault_path)


func _close_commission() -> void:
	$HUD/Commission/Back.release_focus()
	_commission.hide()


func _build_office_marker() -> void:
	# A recon-only marker on the original entrance, not a science target
	# or new map obstacle. It must not cast a shadow into survey renders.
	var marker_root := Node3D.new()
	marker_root.name = "OfficeMarker"
	marker_root.position = Route.local_position(OFFICE_ENTRY)
	add_child(marker_root)
	_box(marker_root, Vector3.ZERO, Vector3(4.0, 3.0, 0.2), Color("#396a60"))
	var plaque := marker_root.get_child(0) as MeshInstance3D
	plaque.layers = RECON_DISPLAY_LAYER
	plaque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var label := Label3D.new()
	label.text = "OFFICE REVIEW"
	label.position = Vector3(0.0, 1.72, 0.20)
	label.layers = RECON_DISPLAY_LAYER
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 48
	label.pixel_size = 0.018
	label.outline_size = 10
	label.modulate = Color("#c0f1db")
	marker_root.add_child(label)


func _build_route() -> void:
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("#a4bbbf")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#e7e5df")
	world.environment.ambient_light_energy = 0.52
	world.environment.fog_enabled = true
	world.environment.fog_light_color = Color("#b7c5c3")
	world.environment.fog_density = 0.005
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -33, 0)
	sun.light_color = Color("#fff0ce")
	sun.light_energy = 0.68
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 72.0
	add_child(sun)
	var span: float = _sites.back().x - _sites.front().x
	var midpoint: float = (_sites.front().x + _sites.back().x) * 0.5
	_box(self, Vector3(midpoint, -0.33, -1.0), Vector3(span + 135.0, 0.50, 165), Color("#817a6e"))
	_box(self, Vector3(midpoint, -0.22, 0.2), Vector3(span + 70.0, 0.4, 17), Color("#54575b"))
	_box(self, Vector3(midpoint, 0, -3.78), Vector3(span + 70.0, 0.24, 2.6), Color("#8d877b"))
	get_child(get_child_count() - 1).set_meta("photo_sidewalk", true)
	_box(self, Vector3(midpoint, 0.02, 4.2), Vector3(span + 70.0, 0.09, 0.14), Color("#c1a879"))
	var walls := [Color("#b88d70"), Color("#969e9c"), Color("#c4a678"), Color("#a48775"),
		Color("#b4aca1")]
	for i in _sites.size():
		var site := _sites[i]
		var height := 5.0 + float((i * 7) % 4) * 0.85
		var facade_start := get_child_count()
		var frontage: String = Route.FRONTAGES[i][0]
		_box(self, Vector3(site.x, height * 0.5, site.z - 3.1), Vector3(9.9, height, 6.1), walls[i % walls.size()])
		get_child(facade_start).set_meta("photo_wall", true)
		_box(self, Vector3(site.x, height, site.z - 2.98), Vector3(9.94, 0.22, 6.32), Color("#514943"))
		_box(self, Vector3(site.x, 2.8, site.z + 0.05), Vector3(9.8, 0.23, 0.30), Color("#5d534c"))
		_box(self, Vector3(site.x + 1.6, 1.34, site.z + 0.014), Vector3(2.05, 2.45, 0.14), Color("#57605b"))
		_box(self, Vector3(site.x - 2.4, 1.6, site.z + 0.017), Vector3(2.65, 1.45, 0.15), Color("#37464c"))
		_box(self, Vector3(site.x - 2.4, 1.6, site.z + 0.10), Vector3(0.07, 1.44, 0.05), Color("#b8aa91"))
		_box(self, Vector3(site.x - 2.4, 1.42, site.z + 0.103), Vector3(2.65, 0.07, 0.05), Color("#b8aa91"))
		_box(self, Vector3(site.x + 1.6, 0.13, site.z + 0.21), Vector3(2.19, 0.19, 0.54), Color("#a29482"))
		_box(self, Vector3(site.x + 4.9, 0.126, site.z + 1.28), Vector3(0.044, 0.012, 2.45), Color("#777368"))
		for mesh_index in range(facade_start, get_child_count()):
			get_child(mesh_index).set_meta("photo_frontage", frontage)
		if i % 4 == 0:
			var lamp_start := get_child_count()
			var lamppost := Vector3(site.x + 4.0, 0, -2.70)
			_box(self, lamppost + Vector3(0, 1.79, 0), Vector3(0.12, 3.36, 0.12), Color("#3c4949"))
			_box(self, lamppost + Vector3(0, 3.46, 0.28), Vector3(0.13, 0.12, 0.62), Color("#3c4949"))
			_box(self, lamppost + Vector3(0, 3.43, 0.55), Vector3(0.21, 0.12, 0.34), Color("#b6ad8f"))
			for mesh_index in range(lamp_start, get_child_count()):
				get_child(mesh_index).set_meta("photo_obstacle", "street_lamp_%02d" % (i + 1))
		var upper_start := get_child_count()
		for column: float in [-3.35, -1.1, 1.1, 3.35]:
			_box(self, Vector3(site.x + column, height - 1.2, site.z + 0.027),
				Vector3(1.12, 1.37, 0.10), Color("#39464c"))
			_box(self, Vector3(site.x + column, height - 1.89, site.z + 0.029),
				Vector3(1.23, 0.11, 0.22), Color("#d5bd9a"))
		for mesh_index in range(upper_start, get_child_count()):
			get_child(mesh_index).set_meta("photo_semantic_frontage", frontage)
		var marker := Label3D.new()
		marker.text = "%02d" % (i + 1)
		marker.layers = RECON_DISPLAY_LAYER
		marker.font_size = 48
		marker.pixel_size = 0.015
		marker.outline_size = 13
		marker.modulate = Color("#ffe2a4")
		marker.position = site + Vector3(0.0, 1.1, 0.20)
		add_child(marker)
		_signs.append(marker)
		_box(self, Vector3(site.x, 0.005, -1.2), Vector3(0.9, 0.01, 0.14), Color("#dbbe77"))


func _build_cart() -> void:
	var wood := Color("#78583d")
	var trim := Color("#a37b51")
	_box(_cart, Vector3(0, 0.33, 0), Vector3(1.22, 0.14, 0.78), wood)
	for z: float in [-0.38, 0.38]:
		_box(_cart, Vector3(0, 0.51, z), Vector3(1.25, 0.28, 0.08), trim)
		_box(_cart, Vector3(0.70, 0.38, z), Vector3(0.60, 0.07, 0.06), wood)
		var wheel := MeshInstance3D.new()
		var tire := CylinderMesh.new()
		tire.top_radius = 0.26
		tire.bottom_radius = 0.26
		tire.height = 0.075
		wheel.mesh = tire
		wheel.layers = RECON_DISPLAY_LAYER
		wheel.rotation_degrees.x = 90.0
		wheel.position = Vector3(0.03, 0.27, z * 1.23)
		wheel.material_override = _material(Color("#282829"))
		_cart.add_child(wheel)
		_box(_cart, Vector3(0.03, 0.27, z * 1.31), Vector3(0.11, 0.11, 0.06), trim)
	_box(_cart, Vector3(-0.55, 0.48, 0), Vector3(0.08, 0.24, 0.74), wood)
	_box(_cart, Vector3(0, 0.95, 0), Vector3(0.055, 0.9, 0.055), Color("#535858"))
	_box(_cart, Vector3(0, RawImage.MOUNT_HEIGHT_M, 0), Vector3(0.20, 0.11, 0.14), Color("#282829"))
	_cart.add_child(ScoutGimbalina.perched(RECON_DISPLAY_LAYER))


func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> void:
	var shape: BoxMesh = _box_shapes.get(size)
	if shape == null:
		shape = BoxMesh.new()
		shape.size = size
		_box_shapes[size] = shape
	var node := MeshInstance3D.new()
	node.mesh = shape
	if parent == _cart:
		node.layers = RECON_DISPLAY_LAYER
	node.material_override = _material(color)
	node.position = at
	parent.add_child(node)


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 0.93
		_materials[color] = material
	return _materials[color]
