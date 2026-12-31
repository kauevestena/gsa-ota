extends SceneTree
const Scope=preload("res://science/hist05_face_scope.gd")
const InputFixture=preload("res://campaign/hist05_scope_inputs.json")
const Expected=preload("res://tests/hist05_scope_expected.json")
const PairLesson=preload("res://campaign/hist_05_pair_range_lesson.gd")
const PairFixture=preload("res://campaign/hist05_pair_range_inputs.json")
const BRIEFING:="res://campaign/hist_05_reference_briefing.tscn"
const PRACTICE:="res://campaign/hist_05_scope_practice.tscn"
func _initialize():_run.call_deferred()
func _run()->void:
    root.size=Vector2i(960,540)
    var files:=DirAccess.get_files_at("user://")
    var dirs:=DirAccess.get_directories_at("user://")
    var native:= "--render" in OS.get_cmdline_user_args()
    if native and DisplayServer.get_name()=="headless":return fail("Native review requires renderer")
    var data:Dictionary=InputFixture.data
    for k in data.cases:
        var actual:=Scope.evaluate(data.cases[k],data.faces,data.required_stop_ids)
        var expected:Dictionary=Expected.data[k]
        if actual.is_empty() or JSON.stringify(actual.full_selected_sweep_ids)!=JSON.stringify(expected.full_selected_sweep_ids) \
                or JSON.stringify(actual.fraction_face_ids)!=JSON.stringify(expected.fraction_face_ids) \
                or actual.valid_face_count!=int(expected.valid_face_count) \
                or absf(actual.valid_image_fraction-float(expected.valid_image_fraction))>1e-12 \
                or actual.valid_image_fraction_passed!=expected.valid_image_fraction_passed:
            return fail("Shared exact scope differs "+k)
    var empty:=Scope.evaluate([],data.faces,data.required_stop_ids)
    if empty.valid_image_fraction!=0.0 or empty.valid_image_fraction_passed:
        return fail("Empty scope cannot pass")
    if not Scope.evaluate(["unknown"],data.faces,data.required_stop_ids).is_empty():
        return fail("Unknown face must fail closed")
    print("GSA_OTA_BUS_INTERMEDIATE_FACE_SCOPE_PASS 2")
    change_scene_to_file(BRIEFING);await scene_changed
    await process_frame;await process_frame
    var card:Control=current_scene.get_node("Center/Content")
    if not Rect2(Vector2.ZERO,root.size).encloses(card.get_global_rect()):
        print(card.get_global_rect(),root.size);return fail("Briefing clipped")
    await tap(KEY_TAB);await tap(KEY_TAB)
    if not card.get_node("Options/Language").has_focus():return fail("Briefing language is not keyboard reachable")
    await tap(KEY_ENTER)
    await process_frame
    if not Rect2(Vector2.ZERO,root.size).encloses(card.get_global_rect()) or card.get_node("Options/BusScope").text!="Praticar fração de imagens":
        return fail("Portuguese briefing layout or practice link differs")
    await tap(KEY_TAB)
    if not card.get_node("Options/BusScope").has_focus():return fail("Practice is not keyboard reachable")
    await tap(KEY_ENTER)
    if not await wait_scene(PRACTICE):return fail("Reference practice not reachable")
    await process_frame;await process_frame
    var page:Control=current_scene.get_node("Center/Content")
    if not Rect2(Vector2.ZERO,root.size).encloses(page.get_global_rect()):return fail("Practice clipped")
    if not page.get_node("Options/Case").has_focus() or not page.get_node("Result").text.contains("9 / 10 = 90.00%") or not page.get_node("Result").text.contains("PASSES"):
        return fail("Initial educational case differs")
    if native and not await screenshot("bus-scope-english"):return fail("English image unavailable")
    await tap(KEY_ENTER)
    if not page.get_node("Result").text.contains("9 / 11 = 81.82%") or not page.get_node("Result").text.contains("FAILS"):
        return fail("Additional failed face case differs")
    await tap(KEY_TAB)
    if not page.get_node("Options/Language").has_focus():return fail("Practice language is not keyboard reachable")
    await tap(KEY_ENTER)
    if not page.get_node("Result").text.contains("9 / 11 = 81,82%") or not page.get_node("Result").text.contains("NÃO PASSA"):
        return fail("Portuguese case differs")
    if native and not await screenshot("bus-scope-portuguese"):return fail("Portuguese image unavailable")
    await tap(KEY_TAB);await tap(KEY_TAB)
    if not page.get_node("Options/Case").has_focus():return fail("Practice case is not keyboard reachable")
    await tap(KEY_ENTER)
    if not page.get_node("Result").text.contains("9 / 10 = 90,00%") or not page.get_node("Sweep").text.contains("14 faces únicas"):
        return fail("Portuguese restored selection differs")
    if not Rect2(Vector2.ZERO,root.size).encloses(page.get_global_rect()):return fail("Portuguese practice clipped")
    await tap(KEY_ESCAPE)
    if not await wait_scene(BRIEFING):return fail("Practice did not return to briefing")
    var lesson_rows:=PairLesson.replay()
    var expected_rows: Array=PairFixture.data.pairs
    if lesson_rows.size()!=3:return fail("Shared range worksheet missing pairs")
    for i in 3:
        if lesson_rows[i].ids!=expected_rows[i].ids:return fail("Pair identities changed")
        for field in ["acute_angle_deg","held_out_error_m","ray_separation_m"]:
            if absf(lesson_rows[i][field]-expected_rows[i][field])>1e-9:
                return fail("Shared range worksheet changed "+field)
        for axis in 3:
            if absf(lesson_rows[i].estimated_enu_m[axis]-expected_rows[i].estimated_enu_m[axis])>1e-9:
                return fail("Shared pair ENU differs")
    card=current_scene.get_node("Center/Content")
    for i in 4:await tap(KEY_TAB)
    if not card.get_node("Options/BusRange").has_focus():return fail("Range worksheet is not keyboard reachable")
    await tap(KEY_ENTER)
    if not await wait_scene("res://campaign/hist_05_pair_range_lesson.tscn"):return fail("Range worksheet not reachable")
    page=current_scene.get_node("Center/Content")
    await process_frame;await process_frame
    if not page.get_node("Options/Reveal").has_focus() or page.get_node("Pair0").text.contains("error"):
        return fail("Errors must start hidden")
    await tap(KEY_ENTER)
    if not page.get_node("Pair0").text.contains("5.8°") or not page.get_node("Pair0").text.contains("error 0.345 m") \
            or not page.get_node("Pair1").text.contains("error 0.750 m") or not page.get_node("Pair2").text.contains("error 1.006 m"):
        return fail("English range worksheet differs")
    if not Rect2(Vector2.ZERO,root.size).grow(-12).encloses(page.get_global_rect()):return fail("English range worksheet clipped")
    if native and not await screenshot("bus-range-english"):return fail("English range worksheet image unavailable")
    await tap(KEY_TAB);await tap(KEY_ENTER)
    if not page.get_node("Pair0").text.contains("5,8°") or not page.get_node("Pair1").text.contains("erro 0,750 m") \
            or not page.get_node("Pair2").text.contains("erro 1,006 m") or not page.get_node("Limit").text.contains("verdade independente"):
        return fail("Portuguese range worksheet differs")
    if not Rect2(Vector2.ZERO,root.size).grow(-12).encloses(page.get_global_rect()):return fail("Portuguese range worksheet clipped")
    if native and not await screenshot("bus-range-portuguese"):return fail("Portuguese range worksheet image unavailable")
    await tap(KEY_ESCAPE)
    if not await wait_scene(BRIEFING) or not current_scene.get_node("Center/Content/Back").has_focus():
        return fail("Range worksheet did not restore briefing")
    print("GSA_OTA_BUS_PAIR_RANGE_LESSON_PASS 3 2")
    if DirAccess.get_files_at("user://")!=files or DirAccess.get_directories_at("user://")!=dirs:
        return fail("Read-only practice wrote user data")
    print("GSA_OTA_BUS_FACE_SCOPE_PRACTICE_PASS 2")
    if native:print("GSA_OTA_BUS_SCOPE_PRACTICE_VISIBLE_PASS 2")
    unload_current_scene();await process_frame;quit(0)
func tap(code:Key)->void:
    var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=true
    Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
    e=e.duplicate();e.pressed=false;Input.parse_input_event(e);Input.flush_buffered_events();await process_frame
func wait_scene(path:String)->bool:
    for i in 20:
        if current_scene!=null and current_scene.scene_file_path==path:return true
        await process_frame
    return false
func fail(s:String):push_error(s);quit(1)

func screenshot(name:String)->bool:
    await process_frame
    await RenderingServer.frame_post_draw
    var img:=root.get_texture().get_image()
    var path:=OS.get_environment("GSA_OTA_STREET_CAPTURE")
    return not path.is_empty() and img!=null and img.get_size()==Vector2i(960,540) and img.save_png(path.path_join(name+".png"))==OK
