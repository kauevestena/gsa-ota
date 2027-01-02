extends "res://tests/hist_01_spotter_keyboard_smoke.gd"
const Store:=preload("res://campaign/hist_01_evidence_store.gd")


func _capture_at(index:int)->Dictionary:
	await _tap(KEY_C)
	var preview:Control=current_scene.get_node("HUD/PhotoPreview")
	for i in 60:
		if preview.visible:
			break
		await process_frame
	var record:Dictionary=current_scene.camera_observation_at(index)
	return record if preview.visible and not record.is_empty() else {}


func _frame(name:String)->bool:
	var folder:=OS.get_environment("GSA_OTA_SPOTTER_EVIDENCE")
	if folder.is_empty():
		return true
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().save_png(folder.path_join(name+".png"))==OK


func _decode(raw:Dictionary)->Image:
	var result:=Image.new()
	return result if result.load_png_from_buffer(raw.png)==OK else null


func _run() -> void:
	if DisplayServer.get_name()=="headless":
		return _fail("Native rendering required")
	if not await _enter_spotter_scout() or not await _travel_to_frontage_five():
		return _fail("No original Commerce Street route")
	var scene:=current_scene
	var cart:Node3D=scene.get_node("Cart")
	var records:Array=[]
	var default:=await _capture_at(0)
	if default.is_empty() or default.metadata.schema!=Sensor.STATIC_SCHEMA:
		return _fail("Default static shutter changed")
	records.append(default)
	await _tap(KEY_ESCAPE)
	await _tap(KEY_H)
	var hazard:Node3D=scene.get_node_or_null("ScoutSpotters")
	if hazard==null or not hazard.enabled:
		return _fail("Opt-in H did not enable hazard")
	var active_clear:=await _capture_at(1)
	if active_clear.is_empty() or active_clear.metadata.schema!=Sensor.ENVIRONMENT_SCHEMA or Sensor.lens_fraction(active_clear.metadata)!=0.0:
		return _fail("First real ordinary shutter was not clear")
	if active_clear.metadata.photo_environment.dynamic_blockers.size()!=2 or active_clear.png==default.png:
		return _fail("Visible spotter actors or opaque snapshot absent")
	records.append(active_clear)
	await _tap(KEY_ESCAPE)
	if not await _await_warning(hazard):
		return _fail("No physical warning")
	var warn_pos:=cart.position
	if not await _frame("spotter-warning"):
		return _fail("Warning render failed")
	if not await _await_flyer(hazard):
		return _fail("No physical flyer obstruction")
	if cart.position!=warn_pos:
		return _fail("Test did not remain at same frontage")
	var dirty_active:=await _capture_at(2)
	if dirty_active.is_empty() or not is_equal_approx(Sensor.lens_fraction(dirty_active.metadata),.35):
		return _fail("Actual dirty shutter lacks fraction")
	if not scene.get_node("HUD/PhotoPreview/Footer").text.contains("35% > 20%"):
		return _fail("No recorded obstruction warning")
	records.append(dirty_active)
	if not await _frame("spotter-dirty-shutter"):
		return _fail("Dirty sensor render failed")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_H)
	if hazard.enabled or hazard.visible or not is_equal_approx(hazard.obstruction,.35):
		return _fail("Pausing ordinary hazards cleaned previous flyer")
	if not await _clean_interruption(hazard):
		return _fail("Moving cart did not interrupt stopped cleaning")
	var dirty_paused:=await _capture_at(3)
	if dirty_paused.is_empty() or not is_equal_approx(Sensor.lens_fraction(dirty_paused.metadata),.35) or not dirty_paused.metadata.photo_environment.dynamic_blockers.is_empty():
		return _fail("Paused dirty exposure lost physical contamination or hid current geometry")
	records.append(dirty_paused)
	await _tap(KEY_ESCAPE)
	if not await _clean_full(hazard):
		return _fail("L held stopped 3 physical seconds did not clean lens")
	var clear_again:=await _capture_at(4)
	if clear_again.is_empty() or not is_zero_approx(Sensor.lens_fraction(clear_again.metadata)):
		return _fail("Cleaned lens did not take clear raw image")
	records.append(clear_again)
	if not await _frame("spotter-cleaned-shutter"):
		return _fail("Clean sensor render failed")
	# Same cart/optic while the actors are hidden: exactly 224 columns
	# have an opaque flyer; every pixel outside must be unchanged.
	if dirty_paused.metadata.pose!=clear_again.metadata.pose:
		return _fail("Dirty/clean comparison pose changed")
	if default.metadata.pose!=clear_again.metadata.pose or default.png!=clear_again.png:
		return _fail("After pausing/cleaning the default Scout frame did not return exactly")
	var evidence:=OS.get_environment("GSA_OTA_SPOTTER_EVIDENCE")
	if not evidence.is_empty():
		for row in [[dirty_paused,"spotter-dirty-raw.png"],[clear_again,"spotter-clear-raw.png"]]:
			var out:=FileAccess.open(evidence.path_join(row[1]),FileAccess.WRITE)
			if out==null:
				return _fail("Raw artifact could not be written")
			out.store_buffer(row[0].png)
			out.close()
	var dirty:=_decode(dirty_paused)
	var clear:=_decode(clear_again)
	if dirty==null or clear==null:
		return _fail("Actual PNGs could not be decoded")
	var affected:=0
	var outside:=0
	for y in Sensor.IMAGE_SIZE.y:
		for x in Sensor.IMAGE_SIZE.x:
			if dirty.get_pixel(x,y)!=clear.get_pixel(x,y):
				if x<224:
					affected+=1
				else:
					outside+=1
	if affected!=80640 or outside!=0:
		return _fail("Actual 35% opaque rendered pixel witness differs "+str([affected,outside]))
	for i in records.size():
		if scene.camera_observation_at(i)!=records[i]:
			return _fail("Rehearsal or cleaning modified a previous shutter")
	await _tap(KEY_ESCAPE)
	await _tap(KEY_U)
	var stored:=Store.load_slot(1)
	if stored.status!="verified" or stored.records!=records:
		return _fail("Actual protected raw copy lacks captured environmental metadata")
	Engine.time_scale=12.0
	RenderingServer.render_loop_enabled=false
	await _drive(300)
	Engine.time_scale=1.0
	RenderingServer.render_loop_enabled=true
	await physics_frame
	await _tap(KEY_SPACE)
	var desk:Control=scene.get_node("HUD/CustodyView")
	if not desk.visible:
		return _fail("No Office protected review at actual curb "+str(cart.position))
	# Leave only the paused dirty shutter selected.
	for i in records.size():
		if i!=3:
			await _tap(KEY_S)
		if i<records.size()-1:
			await _tap(KEY_RIGHT)
	if desk.selected_photo_ids()!=[dirty_paused.metadata.capture_id]:
		return _fail("Dirty archived selection not isolated")
	await _tap(KEY_J)
	if not desk.get_node("ReviewStatus/Scope").text.contains("1 lens >20% (retake)"):
		return _fail("Archived review didn't retain the shutter obstruction")
	if Store.load_slot(1).records!=records:
		return _fail("Protected review modified prior exposure")
	if not await _frame("spotter-archived-review"):
		return _fail("Archived review render failed")
	print("GSA_OTA_SCOUT_SPOTTER_NATIVE_PIXELS_PASS ",affected," ",outside)
	print("GSA_OTA_SCOUT_SPOTTER_CUSTODY_PASS ",records.size()," ",hazard.warning_count," ",hazard.flyer_count," ",hazard.cleaned_count)
	quit()
